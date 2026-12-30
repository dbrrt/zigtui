//! `RowChanges`: edits to a table that are not saved yet, with the old and the
//! new values, to keep or drop them one by one.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ChangedValue = struct {
    column: []const u8,
    /// Null for a row that is new.
    old: ?[]const u8 = null,
    /// Null for a row that is deleted.
    new: ?[]const u8 = null,
};

pub const ChangedRow = struct {
    /// Names the row, such as its key.
    key: []const u8,
    kind: enum { insert, update, delete } = .update,
    items: []const ChangedValue = &.{},
};

pub const RowChanges = struct {
    changes: []const ChangedRow = &.{},
    /// Which of the changes to leave out. Space turns them on and off.
    dropped: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    insert_style: Style = Style.default.withFg(.green),
    update_style: Style = Style.default.withFg(.yellow),
    delete_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn isDropped(self: RowChanges, i: usize) bool {
        return i < self.dropped.len and self.dropped[i];
    }

    /// Changes that would be saved.
    pub fn kept(self: RowChanges) usize {
        var n: usize = 0;
        for (0..self.changes.len) |i| n += @intFromBool(!self.isDropped(i));
        return n;
    }

    /// Space drops the change under the cursor or takes it back in.
    pub fn handleKey(self: *RowChanges, key: Key, area: Rect) bool {
        const total = rows.groupedTotal(self.changes, &.{});
        if (!self.focused or total == 0) return false;
        if (!key.matches(' ', .{})) return rows.handleKey(self, key, total, area.height);
        const place = rows.placeAt(self.changes, &.{}, @min(self.selected, total - 1)).?;
        if (place.group >= self.dropped.len) return false;
        self.dropped[place.group] = !self.dropped[place.group];
        return true;
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *RowChanges, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, rows.groupedTotal(self.changes, &.{})) != .none;
    }

    pub fn render(self: RowChanges, area: Rect, buf: *Buffer) void {
        const total = rows.groupedTotal(self.changes, &.{});
        if (area.isEmpty() or total == 0) return;
        buf.fill(area, " ", self.style);
        var names: u16 = 0;
        for (self.changes) |change| names = @max(names, rows.widest(change.items, "column", area.width / 3));
        var it = rows.visible(self, total, area);
        while (it.next()) |row| {
            const place = rows.placeAt(self.changes, &.{}, row.index).?;
            const change = self.changes[place.group];
            const off = self.isDropped(place.group);
            var base = rows.start(self, row.rect, row.index == @min(self.selected, total - 1), buf);
            if (off) base = self.meta_style.over(base);
            const symbol: []const u8, const word: []const u8, const st = switch (change.kind) {
                .insert => .{ "+ ", "new", self.insert_style },
                .update => .{ "~ ", "changed", self.update_style },
                .delete => .{ "- ", "deleted", self.delete_style },
            };
            const own = if (off) base else st.over(base);
            const item = place.item orelse {
                var rest = rows.left(row.rect, symbol, own, buf);
                rest = rows.right(rest, if (off) "left out" else word, 8, own, buf);
                rows.cut(rest, change.key, base.withBold(), buf);
                continue;
            };
            const value = change.items[item];
            var rest = rows.column(rows.skip(row.rect, 4), value.column, names, self.meta_style.over(base), buf);
            if (value.old) |old| {
                rest = rows.left(rest, old, if (off) base else self.delete_style.over(base), buf);
                if (value.new != null) rest = rows.left(rest, " → ", self.meta_style.over(base), buf);
            }
            if (value.new) |new| rows.cut(rest, new, if (off) base else self.insert_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "old and new values, and a dropped change" {
    var dropped = [_]bool{ false, false };
    var list: RowChanges = .{ .dropped = &dropped, .selected = 3, .changes = &.{
        .{ .key = "orders 7", .items = &.{ .{ .column = "seat", .old = "4", .new = "5" }, .{ .column = "paid", .old = "no", .new = "yes" } } },
        .{ .key = "orders 8", .kind = .delete },
    } };
    const area: Rect = .init(0, 0, 26, 4);
    try testing.expect(list.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(1, list.kept());
    try expectRender(testing.allocator, 26, 4, list,
        \\~ orders 7         changed
        \\    seat 4 → 5
        \\    paid no → yes
        \\- orders 8        left out
    );
}
