//! `Toast`: short messages stacked in a corner, which go away by themselves.
//!
//! ```zig
//! self.toast.push(.success, "Order sent");   // copies the text
//! .tick => self.toast.advance(100),          // milliseconds since the last
//! self.toast.render(frame.area, frame.buffer);  // last, over the rest
//! ```

const Block = @import("block.zig").Block;
const Level = @import("badge.zig").Level;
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

pub const Toast = struct {
    items: [max_items]Item = undefined,
    len: usize = 0,
    corner: enum { top_left, top_right, bottom_left, bottom_right } = .bottom_right,
    /// How long a message stays, 0 for until it is dismissed.
    duration_ms: u32 = 4000,
    max_width: u16 = 40,
    style: Style = .{},

    /// One more pushes the oldest out.
    pub const max_items = 5;
    /// Bytes of a message. The rest is cut.
    pub const max_message = 200;

    pub const Item = struct {
        level: Level,
        /// Milliseconds it has left, or null for no limit.
        left_ms: ?u32,
        bytes: [max_message]u8,
        len: usize,

        pub fn message(self: *const Item) []const u8 {
            return self.bytes[0..self.len];
        }
    };

    pub fn push(self: *Toast, level: Level, message: []const u8) void {
        if (self.len == max_items) self.dismiss(0);
        const kept = if (message.len > max_message) message[0..text.prevBoundary(message, max_message + 1)] else message;
        const item = &self.items[self.len];
        item.* = .{ .level = level, .left_ms = if (self.duration_ms > 0) self.duration_ms else null, .bytes = undefined, .len = kept.len };
        @memcpy(item.bytes[0..kept.len], kept);
        self.len += 1;
    }

    /// Takes away the message at `index`, the oldest being 0.
    pub fn dismiss(self: *Toast, index: usize) void {
        if (index >= self.len) return;
        std.mem.copyForwards(Item, self.items[index .. self.len - 1], self.items[index + 1 .. self.len]);
        self.len -= 1;
    }

    /// Lets time pass, and drops the messages whose time is up. Returns
    /// whether there are any left.
    pub fn advance(self: *Toast, elapsed_ms: u32) bool {
        var i: usize = 0;
        while (i < self.len) {
            const left = if (self.items[i].left_ms) |*ms| blk: {
                ms.* -|= elapsed_ms;
                break :blk ms.*;
            } else 1;
            if (left == 0) self.dismiss(i) else i += 1;
        }
        return self.len > 0;
    }

    /// The area of the message at `index`. The newest is next to the
    /// corner. Empty when there is no room.
    pub fn itemArea(self: *const Toast, index: usize, screen: Rect) Rect {
        const top = self.corner == .top_left or self.corner == .top_right;
        const left = self.corner == .top_left or self.corner == .bottom_left;
        var used: u16 = 0;
        var i = self.len;
        while (i > 0) {
            i -= 1;
            const room = @min(self.max_width, screen.width);
            const content: Content = .{ .text = self.items[i].message() };
            const width = @min(content.width() +| 6, room);
            const height = content.wrappedHeight(width -| 6) +| 2;
            if (used +| height > screen.height or width < 8) return .{};
            if (i == index) return .init(
                if (left) screen.x else screen.right() - width,
                if (top) screen.y + used else screen.bottom() - used - height,
                width,
                height,
            );
            used += height;
        }
        return .{};
    }

    /// A left press on a message dismisses it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Toast, event: MouseEvent, screen: Rect) bool {
        if (!event.isLeft(.press)) return false;
        for (0..self.len) |i| {
            if (!self.itemArea(i, screen).contains(event.position())) continue;
            self.dismiss(i);
            return true;
        }
        return false;
    }

    /// Draws into a corner of `area`, which is usually the whole screen.
    pub fn render(self: Toast, area: Rect, buf: *Buffer) void {
        for (self.items[0..self.len], 0..) |*item, i| {
            const box = self.itemArea(i, area);
            if (box.isEmpty()) continue;
            const color = Style.default.withFg(item.level.color()).over(self.style);
            buf.fill(box, " ", self.style);
            (Block{ .borders = .rounded, .style = color }).render(box, buf);
            _ = buf.setString(box.x + 2, box.y + 1, item.level.symbol(), 1, color);
            (Content{ .text = item.message() }).drawWrapped(.init(box.x + 4, box.y + 1, box.width - 6, box.height - 2), buf, self.style, .left);
        }
    }
};

test "toasts stack, expire and can be dismissed" {
    const testing = std.testing;
    var toast: Toast = .{ .duration_ms = 1000 };
    toast.push(.success, "Sent");
    try testing.expect(toast.advance(600));
    toast.push(.danger, "No noodles");
    const screen: Rect = .init(0, 0, 18, 6);
    try @import("../testing.zig").expectRender(testing.allocator, 18, 6, toast,
        \\        ╭────────╮
        \\        │ ✓ Sent │
        \\        ╰────────╯
        \\  ╭──────────────╮
        \\  │ ✗ No noodles │
        \\  ╰──────────────╯
    );
    try testing.expect(toast.advance(400));
    try testing.expectEqualStrings("No noodles", toast.items[0].message());
    try testing.expect(!toast.handleMouse(.{ .col = 0, .row = 5, .button = .left, .action = .press }, screen));
    try testing.expect(toast.handleMouse(.{ .col = 5, .row = 5, .button = .left, .action = .press }, screen));
    try testing.expect(!toast.advance(1));
    toast.duration_ms = 0;
    for (0..9) |_| toast.push(.info, "x" ** 300);
    try testing.expectEqual(Toast.max_items, toast.len);
    try testing.expect(toast.advance(99_999));
    for (0..12) |w| for (0..8) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        toast.render(buf.area, &buf);
    };
}
