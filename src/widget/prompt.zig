//! `Prompt`: a boxed command line with an icon and an inline suggestion,
//! like the `:` prompt in k9s or vim.
//!
//! The text lives in a `TextInput` the caller owns. Offer keys to that
//! input as usual, and call `complete` for the suggestion.

const std = @import("std");
const block_mod = @import("block.zig");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");
const TextInput = @import("text_input.zig").TextInput;

const Block = block_mod.Block;
const BorderSet = block_mod.BorderSet;
const Buffer = buffer_mod.Buffer;
const Position = geometry.Position;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Prompt = struct {
    input: *const TextInput,
    icon: []const u8 = "> ",
    /// The whole suggested value. The part past the typed text is drawn
    /// after it, when the cursor is at the end.
    suggestion: ?[]const u8 = null,
    borders: BorderSet = .plain,
    style: Style = .{},
    icon_style: Style = .{},
    suggestion_style: Style = Style.default.withDim(),

    /// The first candidate that extends `typed`, or null. Nothing is
    /// suggested before the first character.
    pub fn complete(typed: []const u8, candidates: []const []const u8) ?[]const u8 {
        if (typed.len == 0) return null;
        for (candidates) |candidate| {
            if (candidate.len > typed.len and std.mem.startsWith(u8, candidate, typed))
                return candidate;
        }
        return null;
    }

    /// Where the text goes. Pass its width to `TextInput.scrollToCursor`.
    pub fn inputArea(self: Prompt, area: Rect) Rect {
        const inner = self.block().innerArea(area);
        const icon = @min(text.width(self.icon), inner.width);
        return .init(inner.x + icon, inner.y, inner.width - icon, @min(inner.height, 1));
    }

    pub fn cursorPosition(self: Prompt, area: Rect) ?Position {
        return self.input.cursorPosition(self.inputArea(area));
    }

    pub fn render(self: Prompt, area: Rect, buf: *Buffer) void {
        self.block().render(area, buf);
        const inner = self.block().innerArea(area);
        if (inner.isEmpty()) return;
        _ = buf.setString(inner.x, inner.y, self.icon, inner.width, self.icon_style);

        const field = self.inputArea(area);
        self.input.render(field, buf);

        const typed = self.input.text();
        const whole = self.suggestion orelse return;
        if (self.input.cursor != typed.len or !std.mem.startsWith(u8, whole, typed)) return;
        const x = field.x +| (text.width(typed) -| self.input.offset);
        _ = buf.setString(x, field.y, whole[typed.len..], field.right() -| x, self.suggestion_style);
    }

    fn block(self: Prompt) Block {
        return .{ .borders = self.borders, .style = self.style };
    }
};

const testing = std.testing;
const harness = @import("../testing.zig");

test "prompt completes the first candidate that extends the text" {
    const candidates = [_][]const u8{ "pods", "ports" };
    try testing.expectEqualStrings("pods", Prompt.complete("po", &candidates).?);
    try testing.expectEqualStrings("ports", Prompt.complete("por", &candidates).?);
    try testing.expectEqual(null, Prompt.complete("pods", &candidates));
    try testing.expectEqual(null, Prompt.complete("", &candidates));
}

test "prompt draws the icon, text and suggestion" {
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    try input.setText("po");
    const prompt: Prompt = .{ .input = &input, .suggestion = "pods" };
    var buf = try harness.renderWidget(testing.allocator, 12, 3, prompt);
    defer buf.deinit();
    const screen = try harness.dump(testing.allocator, &buf);
    defer testing.allocator.free(screen);
    try testing.expectEqualStrings(
        \\┌──────────┐
        \\│> pods    │
        \\└──────────┘
    , screen);
    try testing.expect(buf.getCell(5, 1).style.eql(prompt.suggestion_style));
    try testing.expectEqual(Position{ .x = 5, .y = 1 }, prompt.cursorPosition(buf.area).?);

    // Editing in the middle hides the suggestion.
    input.cursor = 0;
    try harness.expectRender(testing.allocator, 12, 3, prompt,
        \\┌──────────┐
        \\│> po      │
        \\└──────────┘
    );
    try harness.expectRender(testing.allocator, 3, 2, prompt, "┌─┐\n└─┘");
}
