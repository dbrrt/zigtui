//! `MessageStream`: what goes back and forth over an open connection, such as
//! a WebSocket, following the newest.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const StreamMessage = struct {
    direction: enum { sent, received, event } = .received,
    /// Drawn on one line. For an event, what happened.
    payload: []const u8 = "",
    time: []const u8 = "",
    /// Null for the length of `payload`.
    bytes: ?u64 = null,
    binary: bool = false,
};

pub const MessageStream = struct {
    /// The oldest first.
    messages: []const StreamMessage = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Stays at the end. Moving up turns it off, and End turns it on.
    follow: bool = true,
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    sent_style: Style = Style.default.withFg(.blue),
    received_style: Style = Style.default.withFg(.green),
    event_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *MessageStream) ?usize {
        return rows.take(&self.picked);
    }

    fn settle(self: *MessageStream, height: u16) void {
        if (!self.follow or self.messages.len == 0) return;
        self.selected = self.messages.len - 1;
        self.offset = self.messages.len -| height;
    }

    /// Enter opens a message.
    pub fn handleKey(self: *MessageStream, key: Key, area: Rect) bool {
        if (!self.focused or self.messages.len == 0) return false;
        self.settle(area.height);
        if (!rows.pickKey(self, key, "picked", self.messages.len, area.height)) return false;
        self.follow = self.selected == self.messages.len - 1;
        return true;
    }

    /// A double click opens a message, and the wheel scrolls.
    pub fn handleMouse(self: *MessageStream, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        self.settle(area.height);
        if (!rows.pickMouse(self, event, "picked", area, self.messages.len)) return false;
        self.follow = self.offset >= self.messages.len -| area.height and self.selected == self.messages.len -| 1;
        return true;
    }

    pub fn render(self: MessageStream, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.messages.len == 0) return rows.cut(rows.rowRect(area, 0), "Nothing yet", self.meta_style.over(self.style), buf);
        var own = self;
        own.settle(area.height);
        const times = rows.widest(self.messages, "time", 12);
        var it = rows.visible(own, self.messages.len, area);
        while (it.next()) |row| {
            const message = self.messages[row.index];
            const base = rows.start(own, row.rect, row.index == @min(own.selected, self.messages.len - 1), buf);
            const symbol: []const u8, const st = switch (message.direction) {
                .sent => .{ "↑", self.sent_style },
                .received => .{ "↓", self.received_style },
                .event => .{ "•", self.event_style },
            };
            const meta = self.meta_style.over(base);
            var rest = row.rect;
            if (times > 0) rest = rows.column(rest, message.time, times, meta, buf);
            rest = rows.skip(rows.left(rest, symbol, st.over(base), buf), 1);
            var a: [32]u8 = undefined;
            if (message.direction != .event) rest = rows.right(rest, format.size(message.bytes orelse message.payload.len, &a), 12, meta, buf);
            if (message.binary) {
                rows.cut(rest, "binary", meta, buf);
            } else rows.cut(rest, message.payload, if (message.direction == .event) st.over(base) else base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "following the newest until the cursor moves up" {
    var stream: MessageStream = .{ .messages = &.{
        .{ .direction = .event, .payload = "connected" },
        .{ .direction = .sent, .payload = "soup" },
        .{ .payload = "ready" },
    } };
    const area: Rect = .init(0, 0, 20, 2);
    try expectRender(testing.allocator, 20, 2, stream,
        \\↑ soup           4 B
        \\↓ ready          5 B
    );
    _ = stream.handleKey(.{ .code = .up }, area);
    try testing.expect(!stream.follow);
    try testing.expectEqual(1, stream.selected);
    _ = stream.handleKey(.{ .code = .end }, area);
    try testing.expect(stream.follow);
}
