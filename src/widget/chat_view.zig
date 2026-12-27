//! `ChatView`: a conversation in bubbles, with a place to write below.
//!
//! ```zig
//! if (try self.chat.handleKey(key, area)) {
//!     if (self.chat.takeSent()) |message| {
//!         try self.send(message);
//!         self.composer.clear();
//!     }
//! }
//! ```
//!
//! For text that arrives in pieces, make the last message longer. The view
//! stays at the end unless the reader has scrolled up.

const Block = @import("block.zig").Block;
const TextArea = @import("text_area.zig").TextArea;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ChatMessage = struct {
    author: []const u8 = "",
    text: []const u8,
    /// Written here, so shown at the right.
    own: bool = false,
    /// Such as the time.
    note: []const u8 = "",
    /// Still being written. Shows a mark at the end.
    streaming: bool = false,
};

pub const ChatView = struct {
    messages: []const ChatMessage,
    /// Where new messages are written, owned by the caller. Without one the
    /// view is for reading only.
    composer: ?*TextArea = null,
    /// First visible row, or null to follow the end.
    at: ?usize = null,
    focused: bool = false,
    sent: bool = false,
    max_bubble_width: u16 = 60,
    /// Rows the composer grows to.
    max_composer_height: u16 = 5,
    style: Style = .{},
    own_style: Style = .{},
    border_style: Style = Style.default.withDim(),
    own_border_style: Style = Style.default.withFg(.blue),
    focused_style: Style = Style.default.withFg(.blue),
    streaming_symbol: []const u8 = "▌",

    fn composerHeight(self: *const ChatView, area: Rect) u16 {
        const composer = self.composer orelse return 0;
        const wanted = std.math.clamp(composer.lineCount(), 1, @max(self.max_composer_height, 1)) + 2;
        return if (area.height > wanted) wanted else 0;
    }

    fn messagesArea(self: *const ChatView, area: Rect) Rect {
        return .init(area.x, area.y, area.width, area.height - self.composerHeight(area));
    }

    fn composerArea(self: *const ChatView, area: Rect) Rect {
        const h = self.composerHeight(area);
        return .init(area.x + @min(area.width, 2), area.bottom() - h + @min(h, 1), area.width -| 4, h -| 2);
    }

    fn textWidth(self: *const ChatView, message: ChatMessage, width: u16) u16 {
        const room = @min(self.max_bubble_width, width / 4 * 3 + width % 4) -| 4;
        var widest = text.width(message.author) +| text.width(message.note) +| 3;
        // No wider than the longest row it is broken into.
        const spans = [_]rich.Span{.{ .text = message.text }};
        const line: rich.Line = .{ .spans = &spans };
        var rows = line.wrap(@max(room, 1), .{});
        while (rows.next()) |row| widest = @max(widest, row.width() +| @intFromBool(message.streaming));
        return @max(@min(widest, room), 1);
    }

    fn rowsOf(self: *const ChatView, message: ChatMessage, width: u16) usize {
        return @as(usize, (Content{ .text = message.text }).wrappedHeight(self.textWidth(message, width))) + 2;
    }

    fn view(self: *const ChatView, area: Rect) Viewport {
        const inside = self.messagesArea(area);
        var out: Viewport = .{ .total = 0, .height = inside.height };
        for (self.messages) |message| out.total += self.rowsOf(message, inside.width);
        out.offset = @min(self.at orelse out.maxOffset(), out.maxOffset());
        return out;
    }

    fn scrollTo(self: *ChatView, offset: usize, area: Rect) void {
        self.at = if (offset >= self.view(area).maxOffset()) null else offset;
    }

    /// The text to send, once. It points into the composer, so clear that
    /// after using it.
    pub fn takeSent(self: *ChatView) ?[]const u8 {
        defer self.sent = false;
        return if (self.sent) self.composer.?.text() else null;
    }

    /// Enter sends and Alt+Enter starts a new line. PageUp and PageDown
    /// scroll. Other keys are for the composer. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *ChatView, key: Key, area: Rect) !bool {
        if (!self.focused) return false;
        const move = Viewport.Move.fromKey(key);
        if (key.is(.page_up) or key.is(.page_down) or (self.composer == null and move != null)) {
            self.scrollTo(self.view(area).scrolled(move orelse return false), area);
            return true;
        }
        const composer = self.composer orelse return false;
        composer.focused = true;
        composer.wrap = true;
        var passed = key;
        if (key.is(.enter)) {
            if (!key.mods.alt) {
                self.sent = std.mem.trim(u8, composer.text(), " \n").len > 0;
                if (self.sent) self.at = null;
                return true;
            }
            passed.mods.alt = false;
        }
        const consumed = try composer.handleKey(passed);
        composer.fit(self.composerArea(area));
        return consumed;
    }

    /// The wheel scrolls, and the composer gets what is on it. Returns
    /// whether the event was consumed.
    pub fn handleMouse(self: *ChatView, event: MouseEvent, area: Rect) bool {
        if (self.messagesArea(area).contains(event.position())) {
            const v = self.view(area);
            self.scrollTo(event.scrolled(v.offset, v.maxOffset()) orelse return false, area);
            return true;
        }
        const composer = self.composer orelse return false;
        return composer.handleMouse(event, self.composerArea(area));
    }

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const ChatView, area: Rect) ?geometry.Position {
        const composer = self.composer orelse return null;
        const inside = self.composerArea(area);
        return if (self.focused and !inside.isEmpty()) composer.cursorPosition(inside) else null;
    }

    pub fn render(self: ChatView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const inside = self.messagesArea(area);
        const v = self.view(area);
        var row: usize = 0;
        for (self.messages) |message| {
            const rows = self.rowsOf(message, inside.width);
            defer row += rows;
            if (row + rows <= v.offset) continue;
            if (row >= v.offset + inside.height) break;
            const width = @min(self.textWidth(message, inside.width) + 4, inside.width);
            const x = if (message.own) inside.right() - width else inside.x;
            self.renderBubble(message, rows, row, v.offset, .init(x, inside.y, width, inside.height), buf);
        }
        const h = self.composerHeight(area);
        if (h == 0) return;
        const box: Rect = .init(area.x, area.bottom() - h, area.width, h);
        (Block{ .borders = .rounded, .style = if (self.focused) self.focused_style else self.border_style }).render(box, buf);
        self.composer.?.render(self.composerArea(area), buf);
    }

    /// `area` is the column of the bubble, over the whole height.
    fn renderBubble(self: ChatView, message: ChatMessage, rows: usize, top: usize, offset: usize, area: Rect, buf: *Buffer) void {
        if (area.width < 5) return;
        const line_style = if (message.own) self.own_border_style else self.border_style;
        const text_style = if (message.own) self.own_style else self.style;
        const spans = [_]rich.Span{.{ .text = message.text }};
        const line: rich.Line = .{ .spans = &spans };
        var wrapped = line.wrap(area.width - 4, .{});
        for (0..rows) |k| {
            const part = if (k > 0 and k + 1 < rows) wrapped.next() else null;
            const row = top + k;
            if (row < offset) continue;
            if (row - offset >= area.height) return;
            const y = area.y + @as(u16, @intCast(row - offset));
            const inner: Rect = .init(area.x + 1, y, area.width - 2, 1);
            if (k == 0 or k + 1 == rows) {
                buf.fill(inner, "─", line_style);
                _ = buf.setCell(area.x, y, if (k == 0) "╭" else "╰", line_style);
                _ = buf.setCell(area.right() - 1, y, if (k == 0) "╮" else "╯", line_style);
                if (k > 0) continue;
                self.renderHead(message, inner, line_style, buf);
                continue;
            }
            _ = buf.setCell(area.x, y, "│", line_style);
            _ = buf.setCell(area.right() - 1, y, "│", line_style);
            const shown = part orelse continue;
            const end = shown.draw(buf, area.x + 2, y, area.width - 4, text_style);
            if (message.streaming and k + 2 == rows and end + 1 < area.right()) _ = buf.setString(end, y, self.streaming_symbol, 1, line_style);
        }
    }

    fn renderHead(self: ChatView, message: ChatMessage, inner: Rect, style: Style, buf: *Buffer) void {
        _ = self;
        var x = inner.x;
        for ([_][]const u8{ message.author, message.note }) |label| {
            if (label.len == 0 or x + 2 >= inner.right()) continue;
            x = buf.setString(x, inner.y, " ", inner.right() - x, style);
            x = buf.setString(x, inner.y, text.truncate(label, inner.right() - x - 1), inner.right() - x, style);
        }
        if (x > inner.x) _ = buf.setString(x, inner.y, " ", inner.right() - x, style);
    }
};

test "bubbles on both sides, following the end" {
    const testing = std.testing;
    var composer: TextArea = .init(testing.allocator);
    defer composer.deinit();
    const messages = [_]ChatMessage{
        .{ .author = "Kim", .text = "Is the soup ready?" },
        .{ .text = "Two minutes", .own = true, .streaming = true },
    };
    var chat: ChatView = .{ .messages = &messages, .composer = &composer, .focused = true };
    const area: Rect = .init(0, 0, 24, 9);
    try @import("../testing.zig").expectRender(testing.allocator, 24, 9, chat,
        \\│ Is the soup │
        \\│ ready?      │
        \\╰─────────────╯
        \\        ╭──────────────╮
        \\        │ Two minutes▌ │
        \\        ╰──────────────╯
        \\╭──────────────────────╮
        \\│                      │
        \\╰──────────────────────╯
    );
    try testing.expect(try chat.handleKey(.{ .code = .page_up }, area));
    try testing.expectEqual(0, chat.at);
    try testing.expect(chat.handleMouse(.{ .col = 1, .row = 1, .button = .none, .action = .scroll_down }, area));
    try testing.expectEqual(null, chat.at);
    try testing.expect(try chat.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(null, chat.takeSent());
    _ = try chat.handleKey(.{ .code = .{ .char = 'k' } }, area);
    _ = try chat.handleKey(.{ .code = .enter, .mods = .{ .alt = true } }, area);
    _ = try chat.handleKey(.{ .code = .{ .char = 'l' } }, area);
    try testing.expectEqual(4, chat.composerHeight(area));
    _ = try chat.handleKey(.{ .code = .enter }, area);
    try testing.expectEqualStrings("k\nl", chat.takeSent().?);
    try testing.expectEqual(null, chat.takeSent());
    for (0..14) |w| for (0..9) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        chat.render(buf.area, &buf);
    };
}
