//! `ShortcutBar`: a bottom function-key or chord strip (`F1 Help  F2 Ticket`)
//! that activates items by keyboard or mouse click.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Shortcut = struct {
    key_label: []const u8,
    label: []const u8,
    key: ?Key = null,
    enabled: bool = true,
};

pub const ShortcutBar = struct {
    items: []const Shortcut = &.{},
    triggered: ?usize = null,
    gap: u16 = 2,
    style: Style = .{},
    key_style: Style = Style.default.withReverse().withBold(),
    label_style: Style = .{},
    disabled_style: Style = Style.default.withDim(),

    /// Index of the shortcut activated by key or click, once.
    pub fn takeTriggered(self: *ShortcutBar) ?usize {
        return rows.take(&self.triggered);
    }

    fn matchesItem(item: Shortcut, key: Key) bool {
        if (!item.enabled) return false;
        if (item.key) |k| return std.meta.eql(k, key);
        if (item.key_label.len >= 2 and (item.key_label[0] == 'F' or item.key_label[0] == 'f')) {
            const n = std.fmt.parseUnsigned(u8, item.key_label[1..], 10) catch return false;
            return key.mods == (Key.Mods{}) and switch (key.code) {
                .f => |fn_num| fn_num == n,
                else => false,
            };
        }
        if (item.key_label.len == 1) {
            return key.matches(std.ascii.toLower(item.key_label[0]), .{});
        }
        return false;
    }

    fn itemWidth(item: Shortcut) u16 {
        const kw = text.width(item.key_label);
        const lw = text.width(item.label);
        return if (lw > 0) kw +| 1 +| lw else kw;
    }

    fn itemRect(self: ShortcutBar, area: Rect, target: usize) ?Rect {
        if (area.isEmpty() or target >= self.items.len) return null;
        var x = area.x;
        for (self.items[0 .. target + 1], 0..) |item, i| {
            if (i > 0) x +|= self.gap;
            const w = itemWidth(item);
            if (w == 0 or x +| w > area.right()) return null;
            if (i == target) return .init(x, area.y, w, 1);
            x +|= w;
        }
        return null;
    }

    /// Triggers the first enabled shortcut matching `key`.
    pub fn handleKey(self: *ShortcutBar, key: Key) bool {
        for (self.items, 0..) |item, i| {
            if (matchesItem(item, key)) {
                self.triggered = i;
                return true;
            }
        }
        return false;
    }

    /// Triggers an enabled shortcut when left-clicked.
    pub fn handleMouse(self: *ShortcutBar, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or area.isEmpty()) return false;
        const pos = event.position();
        for (self.items, 0..) |item, i| {
            const rect = self.itemRect(area, i) orelse break;
            if (rect.contains(pos)) {
                if (!item.enabled) return false;
                self.triggered = i;
                return true;
            }
        }
        return false;
    }

    pub fn render(self: ShortcutBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const top = rows.rowRect(area, 0);
        buf.fill(top, " ", self.style);

        for (self.items, 0..) |item, i| {
            const rect = self.itemRect(top, i) orelse break;
            const key_st = if (item.enabled)
                self.key_style.over(self.style)
            else
                self.disabled_style.over(self.style);
            const lbl_st = if (item.enabled)
                self.label_style.over(self.style)
            else
                self.disabled_style.over(self.style);
            var r = rows.left(rect, item.key_label, key_st, buf);
            if (item.label.len > 0) {
                r = rows.skip(r, 1);
                _ = rows.left(r, item.label, lbl_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "shortcut bar renders function keys and handles clicks and keys" {
    var bar: ShortcutBar = .{
        .items = &.{
            .{ .key_label = "F1", .label = "Help" },
            .{ .key_label = "F2", .label = "Ticket" },
            .{ .key_label = "F9", .label = "Void", .enabled = false },
        },
    };
    const area: Rect = .init(0, 0, 32, 1);
    try expectRender(testing.allocator, 32, 1, bar, "F1 Help  F2 Ticket  F9 Void");
    try testing.expect(bar.handleKey(.{ .code = .{ .f = 2 } }));
    try testing.expectEqual(@as(usize, 1), bar.takeTriggered().?);
    try testing.expect(!bar.handleKey(.{ .code = .{ .f = 9 } }));
    try testing.expect(bar.handleMouse(.{ .col = 1, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(usize, 0), bar.takeTriggered().?);
    try expectRender(testing.allocator, 0, 0, bar, "");
    try expectRender(testing.allocator, 1, 1, bar, "");
}
