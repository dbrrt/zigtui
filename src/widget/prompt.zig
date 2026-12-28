//! `Prompt`: a boxed command line with an icon and an inline suggestion,
//! like the `:` prompt in k9s or vim.
//!
//! The text lives in a `TextInput` the caller owns. Offer keys to that
//! input as usual, and call `complete` for the suggestion.

const std = @import("std");
const block_mod = @import("block.zig");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const List = @import("list.zig").List;
const style_mod = @import("../style.zig");
const text = @import("../text.zig");
const TextInput = @import("text_input.zig").TextInput;

const Block = block_mod.Block;
const BorderSet = block_mod.BorderSet;
const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const Position = geometry.Position;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Prompt = struct {
    input: *const TextInput,
    icon: []const u8 = "> ",
    /// The whole suggested value. The part past the typed text is drawn
    /// after it, when the cursor is at the end.
    suggestion: ?[]const u8 = null,
    /// Candidates to list next to the prompt, see `matching`.
    suggestions: []const []const u8 = &.{},
    /// The one that is picked, if any.
    selected: ?usize = null,
    selected_style: Style = Style.default.withReverse(),
    popup_style: Style = .{},
    /// Most rows the list shows before it scrolls.
    max_popup_height: u16 = 6,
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

    /// The candidates that start with `typed`, in `out`. All of them while
    /// nothing is typed.
    pub fn matching(typed: []const u8, candidates: []const []const u8, out: [][]const u8) [][]const u8 {
        var n: usize = 0;
        for (candidates) |candidate| {
            if (n == out.len) break;
            if (!std.mem.startsWith(u8, candidate, typed)) continue;
            out[n] = candidate;
            n += 1;
        }
        return out[0..n];
    }

    /// Where Up and Down take `selected`. Up from the first goes back to the
    /// text. Null when the key is not one of them.
    pub fn moveSelected(self: Prompt, key: Key) ?(?usize) {
        const n = self.suggestions.len;
        if (n == 0) return null;
        if (key.is(.down)) return if (self.selected) |i| @min(i +| 1, n - 1) else 0;
        if (key.is(.up)) {
            const i = self.selected orelse return null;
            return @as(?usize, if (i == 0) null else i - 1);
        }
        return null;
    }

    /// Where the list goes: under the prompt, or above it when there is more
    /// room. Empty when there is nothing to list.
    pub fn popupArea(self: Prompt, area: Rect, screen: Rect) Rect {
        if (self.suggestions.len == 0) return .{};
        const wanted = std.math.lossyCast(u16, @min(self.suggestions.len, self.max_popup_height)) + 2;
        const below = screen.bottom() -| area.bottom();
        const above = area.y -| screen.y;
        if (below >= wanted or below >= above) return .init(area.x, area.bottom(), area.width, @min(wanted, below));
        const h = @min(wanted, above);
        return .init(area.x, area.y - h, area.width, h);
    }

    /// Draws the list. Call it after the rest of the frame.
    pub fn renderPopup(self: Prompt, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.suggestions.len == 0) return;
        buf.fill(area, " ", self.popup_style);
        const frame: Block = .{ .borders = self.borders, .style = self.popup_style };
        frame.render(area, buf);
        var list: List = .{
            .items = self.suggestions,
            .selected = self.selected,
            .style = self.popup_style,
            .selected_style = self.selected_style,
            .highlight_symbol = "",
            .ellipsis = "…",
        };
        const inner = frame.innerArea(area);
        list.scrollToSelected(inner.height);
        list.render(inner, buf);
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

test "suggestions are listed and picked" {
    const gpa = std.testing.allocator;
    var input = TextInput.init(gpa);
    defer input.deinit();
    var out: [4][]const u8 = undefined;
    var prompt: Prompt = .{ .input = &input, .suggestions = Prompt.matching("p", &.{ "pods", "nodes", "pv" }, &out) };
    try std.testing.expectEqual(2, prompt.suggestions.len);
    try std.testing.expectEqual(null, prompt.moveSelected(.{ .code = .up }));
    prompt.selected = prompt.moveSelected(.{ .code = .down }).?;
    prompt.selected = prompt.moveSelected(.{ .code = .down }).?;
    prompt.selected = prompt.moveSelected(.{ .code = .down }).?;
    try std.testing.expectEqual(1, prompt.selected);

    const screen: Rect = .init(0, 0, 8, 7);
    try std.testing.expectEqual(Rect.init(0, 3, 8, 4), prompt.popupArea(.init(0, 0, 8, 3), screen));
    try std.testing.expectEqual(Rect.init(0, 0, 8, 4), prompt.popupArea(.init(0, 4, 8, 3), screen));
    var buf = try Buffer.init(gpa, .init(0, 0, 8, 4));
    defer buf.deinit();
    prompt.renderPopup(buf.area, &buf);
    try std.testing.expectEqualStrings("p", buf.getCell(1, 1).bytes());
    try std.testing.expect(buf.getCell(1, 2).style.mods.reverse);
    prompt.selected = 0;
    try std.testing.expectEqual(@as(?usize, null), prompt.moveSelected(.{ .code = .up }).?);
}
