//! `PromptComposer`: a box to write to an agent in. It grows with the text
//! and brings back what was sent before.
//!
//! ```zig
//! if (try self.composer.handleKey(key, area)) {
//!     if (self.composer.takeSent()) |prompt| try self.ask(prompt);
//!     if (self.composer.takeInterrupt()) self.stop();
//! }
//! ```
//!
//! Give it the rows that `height` says, asked for before each frame.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Spinner = @import("spinner.zig").Spinner;
const TextArea = @import("text_area.zig").TextArea;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text_mod = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PromptComposer = struct {
    input: TextArea,
    /// What was sent, the oldest first.
    history: std.ArrayList([]const u8) = .empty,
    /// The one of those that is in the box.
    recalled: ?usize = null,
    /// What was in the box before.
    draft: std.ArrayList(u8) = .empty,
    sent: bool = false,
    interrupted: bool = false,
    /// The agent is at work. Escape then asks to stop it. Sending goes on
    /// working, for the app to queue.
    busy: bool = false,
    focused: bool = true,
    /// Rows of text it grows to.
    max_rows: u16 = 8,
    /// On the lower edge, such as the model at the left and keys at the right.
    note: Content = .{ .text = "" },
    hint: Content = .{ .text = "" },
    /// Advanced by `tick`.
    counter: usize = 0,
    borders: BorderSet = .rounded,
    symbol: []const u8 = "❯",
    border_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withFg(.blue),
    symbol_style: Style = Style.default.withBold(),
    note_style: Style = Style.default.withDim(),

    /// Prompts it remembers.
    pub const max_history = 100;

    pub fn init(allocator: std.mem.Allocator) PromptComposer {
        var input: TextArea = .init(allocator);
        input.wrap = true;
        return .{ .input = input };
    }

    pub fn deinit(self: *PromptComposer) void {
        const allocator = self.input.allocator;
        for (self.history.items) |prompt| allocator.free(prompt);
        self.history.deinit(allocator);
        self.draft.deinit(allocator);
        self.input.deinit();
        self.* = undefined;
    }

    pub fn text(self: *const PromptComposer) []const u8 {
        return self.input.text();
    }

    /// Advances the animation. Call this from your `.tick` handler.
    pub fn tick(self: *PromptComposer) void {
        self.counter +%= 1;
    }

    /// The prompt to send, once. It is valid until the next one is sent.
    pub fn takeSent(self: *PromptComposer) ?[]const u8 {
        defer self.sent = false;
        return if (self.sent) self.history.getLastOrNull() else null;
    }

    /// Whether the user asked to stop the agent, once.
    pub fn takeInterrupt(self: *PromptComposer) bool {
        defer self.interrupted = false;
        return self.interrupted;
    }

    /// Adds a prompt to those that Up brings back, such as one from the last
    /// time the app ran.
    pub fn remember(self: *PromptComposer, prompt: []const u8) !void {
        const allocator = self.input.allocator;
        if (self.history.getLastOrNull()) |last| if (std.mem.eql(u8, last, prompt)) return;
        try self.history.ensureUnusedCapacity(allocator, 1);
        const copy = try allocator.dupe(u8, prompt);
        if (self.history.items.len >= max_history) allocator.free(self.history.orderedRemove(0));
        self.history.appendAssumeCapacity(copy);
    }

    fn textArea(self: *const PromptComposer, area: Rect) Rect {
        const inside = (Block{ .padding = .symmetric(1, 0) }).innerArea(area);
        const indent = @min(text_mod.width(self.symbol) +| 1, inside.width);
        return .init(inside.x + indent, inside.y, inside.width - indent, inside.height);
    }

    fn fit(self: *PromptComposer, area: Rect) void {
        self.input.fit(area);
        // After growing there is room for the rows above.
        self.input.scroll = @min(self.input.scroll, std.math.lossyCast(u16, self.input.rowCount() -| area.height));
    }

    /// Rows it takes at this width, with its border.
    pub fn height(self: *PromptComposer, width: u16) u16 {
        const most = @max(self.max_rows, 1);
        self.fit(self.textArea(.init(0, 0, width, most +| 2)));
        return @as(u16, @intCast(@min(self.input.rowCount(), most))) +| 2;
    }

    /// Enter sends, and Alt+Enter or Shift+Enter starts a new line. Up on the
    /// first row and Down on the last go through what was sent. Other keys
    /// edit. Returns whether the key was consumed.
    pub fn handleKey(self: *PromptComposer, key: Key, area: Rect) !bool {
        if (!self.focused) return false;
        self.input.focused = true;
        defer self.fit(self.textArea(area));
        var passed = key;
        switch (key.code) {
            .escape => {
                if (!self.busy) return false;
                self.interrupted = true;
                return true;
            },
            .enter => {
                if (!key.mods.alt and !key.mods.shift) {
                    try self.send();
                    return true;
                }
                passed.mods = .{};
            },
            .up, .down => {
                const before = self.input.cursor;
                _ = try self.input.handleKey(key);
                if (self.input.cursor != before or key.mods.shift) return true;
                return self.recall(key.is(.up));
            },
            else => {},
        }
        const consumed = try self.input.handleKey(passed);
        // An edited one is a new prompt.
        if (self.recalled) |i| {
            if (!std.mem.eql(u8, self.history.items[i], self.text())) self.recalled = null;
        }
        return consumed;
    }

    fn send(self: *PromptComposer) !void {
        if (std.mem.trim(u8, self.text(), " \t\n").len == 0) return;
        try self.remember(self.text());
        self.sent = true;
        self.recalled = null;
        self.input.clear();
    }

    fn recall(self: *PromptComposer, older: bool) !bool {
        const prompts = self.history.items;
        const to: ?usize = if (older) to: {
            const from = self.recalled orelse prompts.len;
            if (from == 0) return false;
            break :to from - 1;
        } else to: {
            const from = self.recalled orelse return false;
            break :to if (from + 1 < prompts.len) from + 1 else null;
        };
        if (self.recalled == null) {
            self.draft.clearRetainingCapacity();
            try self.draft.appendSlice(self.input.allocator, self.text());
        }
        try self.input.setText(if (to) |i| prompts[i] else self.draft.items);
        self.recalled = to;
        return true;
    }

    /// Inserts text from a `.paste` event.
    pub fn paste(self: *PromptComposer, pasted: []const u8) !void {
        try self.input.paste(pasted);
        self.recalled = null;
    }

    /// The mouse moves the cursor, selects and scrolls. Returns whether the
    /// event was consumed.
    pub fn handleMouse(self: *PromptComposer, event: MouseEvent, area: Rect) bool {
        return self.input.handleMouse(event, self.textArea(area));
    }

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const PromptComposer, area: Rect) ?geometry.Position {
        return if (self.focused) self.input.cursorPosition(self.textArea(area)) else null;
    }

    pub fn render(self: PromptComposer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const line_style = if (self.focused) self.focused_style else self.border_style;
        (Block{ .borders = self.borders, .style = line_style }).render(area, buf);
        const inside = self.textArea(area);
        if (inside.isEmpty()) return;

        const mark: Rect = .init(area.x + 2, inside.y, inside.x - area.x - 2, 1);
        if (self.busy) {
            (Spinner{ .counter = self.counter, .style = self.symbol_style }).render(mark, buf);
        } else _ = buf.setString(mark.x, mark.y, self.symbol, mark.width, self.symbol_style);
        var input = self.input;
        input.focused = self.focused;
        input.render(inside, buf);

        // The lower edge, inside its corners. The hint goes first if both do
        // not fit.
        if (area.height < 3) return;
        const edge: Rect = .init(area.x + 2, area.bottom() - 1, area.width -| 4, 1);
        const note = drawNote(self.note, edge, .left, self.note_style, buf);
        if (self.hint.width() +| 2 +| note < edge.width) _ = drawNote(self.hint, edge, .right, self.note_style, buf);
    }

    /// Draws with a blank on both sides. Returns the columns that takes.
    fn drawNote(content: Content, edge: Rect, alignment: rich.Alignment, st: Style, buf: *Buffer) u16 {
        const w = @min(content.width() +| 2, edge.width);
        if (w <= 2) return 0;
        const x = rich.alignedX(alignment, edge, w);
        buf.fill(.init(x, edge.y, w, 1), " ", st);
        content.draw(.init(x + 1, edge.y, w - 2, 1), buf, st, .left, "…");
        return w;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

fn write(composer: *PromptComposer, letters: []const u8, area: Rect) !void {
    for (letters) |c| _ = try composer.handleKey(.{ .code = .{ .char = c } }, area);
}

test "it grows, sends and brings back what was sent" {
    var composer: PromptComposer = .init(testing.allocator);
    defer composer.deinit();
    composer.note = .{ .text = "fast" };
    composer.hint = .{ .text = "⏎ send" };
    var area: Rect = .init(0, 0, 24, 3);
    try testing.expectEqual(3, composer.height(24));

    try write(&composer, "one", area);
    try testing.expect(try composer.handleKey(.{ .code = .enter, .mods = .{ .alt = true } }, area));
    try write(&composer, "two", area);
    area.height = composer.height(24);
    try testing.expectEqual(4, area.height);
    try expectRender(testing.allocator, 24, 4, composer,
        \\╭──────────────────────╮
        \\│ ❯ one                │
        \\│   two                │
        \\╰─ fast ────── ⏎ send ─╯
    );
    try testing.expectEqual(geometry.Position{ .x = 7, .y = 2 }, composer.cursorPosition(area).?);

    try testing.expectEqual(null, composer.takeSent());
    try testing.expect(try composer.handleKey(.{ .code = .enter }, area));
    try testing.expectEqualStrings("one\ntwo", composer.takeSent().?);
    try testing.expectEqual(null, composer.takeSent());
    try testing.expectEqualStrings("", composer.text());
    _ = try composer.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(null, composer.takeSent());

    try write(&composer, "new", area);
    try testing.expect(try composer.handleKey(.{ .code = .up }, area));
    try testing.expectEqualStrings("one\ntwo", composer.text());
    // First to the row above, and then there is nothing older.
    try testing.expect(try composer.handleKey(.{ .code = .up }, area));
    try testing.expect(!try composer.handleKey(.{ .code = .up }, area));
    try testing.expect(try composer.handleKey(.{ .code = .down }, area));
    try testing.expect(try composer.handleKey(.{ .code = .down }, area));
    try testing.expectEqualStrings("new", composer.text());
    try testing.expect(!try composer.handleKey(.{ .code = .down }, area));
}

test "a prompt that was brought back and edited is a new one" {
    var composer: PromptComposer = .init(testing.allocator);
    defer composer.deinit();
    const area: Rect = .init(0, 0, 20, 3);
    try composer.remember("a");
    try composer.remember("b");
    try composer.remember("b");
    try testing.expectEqual(2, composer.history.items.len);
    _ = try composer.handleKey(.{ .code = .up }, area);
    try write(&composer, "!", area);
    try testing.expectEqual(null, composer.recalled);
    _ = try composer.handleKey(.{ .code = .up }, area);
    _ = try composer.handleKey(.{ .code = .down }, area);
    try testing.expectEqualStrings("b!", composer.text());
    for (0..PromptComposer.max_history + 5) |i| try composer.remember(if (i % 2 == 0) "x" else "y");
    try testing.expectEqual(PromptComposer.max_history, composer.history.items.len);
}

test "escape stops the agent only while it works" {
    var composer: PromptComposer = .init(testing.allocator);
    defer composer.deinit();
    const area: Rect = .init(0, 0, 20, 3);
    try testing.expect(!try composer.handleKey(.{ .code = .escape }, area));
    composer.busy = true;
    try testing.expect(try composer.handleKey(.{ .code = .escape }, area));
    try testing.expect(composer.takeInterrupt());
    try testing.expect(!composer.takeInterrupt());
}
