//! `NotificationCenter`: messages that stay until they are read, next to
//! `Toast`, whose messages go away.
//!
//! ```zig
//! self.center.push(.danger, "Backup failed", .{ .at = now, .action = "Retry", .id = 3 });
//! if (self.center.takeAction()) |id| ...
//! ```

const Level = @import("badge.zig").Level;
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

pub const NotificationCenter = struct {
    /// The newest first.
    items: [max_items]Item = undefined,
    len: usize = 0,
    selected: usize = 0,
    /// First visible message.
    offset: usize = 0,
    focused: bool = false,
    /// The current time in seconds, for the age of messages.
    now: i64 = 0,
    empty_text: []const u8 = "Nothing new",
    action: ?usize = null,
    style: Style = .{},
    unread_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    time_style: Style = Style.default.withDim(),
    accent_style: Style = Style.default.withFg(.blue),

    /// One more pushes the oldest out.
    pub const max_items = 50;
    /// Bytes of a message. The rest is cut.
    pub const max_message = 200;
    const row_height = 2;

    pub const Item = struct {
        level: Level,
        read: bool,
        at: i64,
        action: []const u8,
        id: usize,
        bytes: [max_message]u8,
        len: usize,

        pub fn message(self: *const Item) []const u8 {
            return self.bytes[0..self.len];
        }
    };

    pub const PushOptions = struct {
        /// When it happened, in seconds.
        at: i64 = 0,
        /// What Enter does, such as "Retry". Must stay valid.
        action: []const u8 = "",
        /// What `takeAction` returns.
        id: usize = 0,
    };

    /// Copies the message.
    pub fn push(self: *NotificationCenter, level: Level, message: []const u8, options: PushOptions) void {
        self.len = @min(self.len + 1, max_items);
        std.mem.copyBackwards(Item, self.items[1..self.len], self.items[0 .. self.len - 1]);
        const kept = if (message.len > max_message) message[0..text.prevBoundary(message, max_message + 1)] else message;
        self.items[0] = .{ .level = level, .read = false, .at = options.at, .action = options.action, .id = options.id, .bytes = undefined, .len = kept.len };
        @memcpy(self.items[0].bytes[0..kept.len], kept);
        // The selection stays on its message.
        if (self.len > 1 and self.focused) {
            self.selected = @min(self.selected +| 1, self.len - 1);
            if (self.offset > 0) self.offset +|= 1;
        }
    }

    pub fn unreadCount(self: *const NotificationCenter) usize {
        var n: usize = 0;
        for (self.items[0..self.len]) |item| n += @intFromBool(!item.read);
        return n;
    }

    pub fn markAllRead(self: *NotificationCenter) void {
        for (self.items[0..self.len]) |*item| item.read = true;
    }

    pub fn remove(self: *NotificationCenter, index: usize) void {
        if (index >= self.len) return;
        std.mem.copyForwards(Item, self.items[index .. self.len - 1], self.items[index + 1 .. self.len]);
        self.len -= 1;
        self.selected = @min(self.selected, self.len -| 1);
    }

    /// The `id` of the message whose action was asked for, once.
    pub fn takeAction(self: *NotificationCenter) ?usize {
        defer self.action = null;
        return self.action;
    }

    fn view(self: *const NotificationCenter, area: Rect) Viewport {
        return .{ .total = self.len, .height = area.height / row_height, .offset = self.offset };
    }

    fn act(self: *NotificationCenter, i: usize) void {
        self.items[i].read = true;
        if (self.items[i].action.len > 0) self.action = self.items[i].id;
    }

    /// Up, Down and paging move. Enter marks as read and asks for the
    /// action, r turns read on and off, a marks all as read, and Delete or x
    /// removes. Returns whether the key was consumed.
    pub fn handleKey(self: *NotificationCenter, key: Key, area: Rect) bool {
        if (!self.focused or self.len == 0 or key.mods.ctrl or key.mods.alt) return false;
        const at = @min(self.selected, self.len - 1);
        switch (key.code) {
            .enter => self.act(at),
            .delete => self.remove(at),
            .char => |c| switch (c) {
                'r' => self.items[at].read = !self.items[at].read,
                'a' => self.markAllRead(),
                'x' => self.remove(at),
                else => return false,
            },
            else => self.selected = self.view(area).moved(at, Viewport.Move.fromKey(key) orelse return false),
        }
        self.offset = @min(self.view(area).reveal(self.selected), self.view(area).maxOffset());
        return true;
    }

    /// A left press selects and marks as read, one on the action asks for
    /// it, and the wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *NotificationCenter, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (event.scrolled(self.offset, self.view(area).maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        const line = event.row - area.y;
        const i = self.offset +| line / row_height;
        if (!event.isLeft(.press) or i >= self.len) return false;
        self.selected = i;
        self.items[i].read = true;
        const box = self.actionArea(i, .init(area.x, event.row, area.width, 1));
        if (line % row_height == 1 and box.contains(event.position())) self.act(i);
        return true;
    }

    fn actionArea(self: *const NotificationCenter, i: usize, row: Rect) Rect {
        const label = self.items[i].action;
        const w = text.width(label) + 2;
        return if (label.len == 0 or w + 12 > row.width) .{} else .init(row.right() - w, row.y, w, 1);
    }

    pub fn render(self: NotificationCenter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        if (self.len == 0) return (Content{ .text = self.empty_text }).draw(area, buf, self.time_style, .left, "…");
        for (0..(area.height + 1) / row_height) |k| {
            const i = self.offset +| k;
            if (i >= self.len) return;
            const y = area.y + @as(u16, @intCast(k)) * row_height;
            const item = &self.items[i];
            const here = self.focused and i == self.selected;
            const base = if (item.read) self.style else self.unread_style.over(self.style);
            const row: Rect = .init(area.x, y, area.width, 1);
            if (!item.read) _ = buf.setString(row.x, y, "●", row.width, self.accent_style);
            if (row.width < 5) continue;
            _ = buf.setString(row.x + 2, y, item.level.symbol(), 1, Style.default.withFg(item.level.color()).over(self.style));
            const message: Rect = .init(row.x + 4, y, row.width - 4, 1);
            const st = if (here) self.selected_style.over(base) else base;
            if (here) buf.fill(message, " ", st);
            (Content{ .text = item.message() }).draw(message, buf, st, .left, "…");
            if (y + 1 >= area.bottom()) return;
            const below: Rect = .init(row.x, y + 1, row.width, 1);
            const action = self.actionArea(i, below);
            var scratch: [48]u8 = undefined;
            const seconds: u64 = @intCast(@max(self.now -| item.at, 0));
            const n, const unit = if (seconds < 3600) .{ seconds / 60, "min" } else if (seconds < 86400) .{ seconds / 3600, "h" } else .{ seconds / 86400, "d" };
            const age = if (n == 0) "just now" else std.fmt.bufPrint(&scratch, "{d} {s} ago", .{ n, unit }) catch unreachable;
            (Content{ .text = age }).draw(.init(message.x, y + 1, message.width - action.width, 1), buf, self.time_style, .left, "…");
            if (!action.isEmpty()) {
                var x = action.x;
                for ([_][]const u8{ "[", item.action, "]" }) |part| x = buf.setString(x, y + 1, part, action.right() - x, self.accent_style);
            }
        }
    }
};

test "messages are read, acted on and removed" {
    const testing = std.testing;
    var center: NotificationCenter = .{ .focused = true, .now = 200 };
    center.push(.success, "Sent", .{ .at = 100 });
    center.push(.danger, "No paper", .{ .at = 190, .action = "Retry", .id = 7 });
    try testing.expectEqual(1, center.selected);
    const area: Rect = .init(0, 0, 24, 4);
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    center.render(area, &buf);
    try testing.expectEqualStrings("N", buf.getCell(4, 0).bytes());
    try testing.expectEqualStrings("[", buf.getCell(17, 1).bytes());
    try testing.expect(center.handleMouse(.{ .col = 18, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(7, center.takeAction());
    try testing.expectEqual(1, center.unreadCount());
    _ = center.handleKey(.{ .code = .delete }, area);
    try testing.expectEqualStrings("Sent", center.items[0].message());
    _ = center.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(null, center.takeAction());
    try testing.expectEqual(0, center.unreadCount());
    for (0..60) |i| center.push(.info, "é" ** 150, .{ .at = @intCast(i) });
    try testing.expectEqual(200, center.items[0].len);
    _ = center.handleKey(.{ .code = .end }, area);
    try testing.expectEqual(48, center.offset);
    for (0..20) |w| for (0..5) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        center.render(small.area, &small);
    };
}
