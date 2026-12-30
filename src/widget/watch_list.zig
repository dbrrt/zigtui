//! `WatchList`: debugger watch expressions with their current value, a mark
//! when one changed since the last stop, and a row to add another.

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

pub const WatchExpr = struct {
    expr: []const u8,
    value: []const u8 = "",
    type_name: []const u8 = "",
    changed: bool = false,
    is_error: bool = false,
};

pub const WatchList = struct {
    watches: []const WatchExpr = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan),
    changed_style: Style = Style.default.withFg(.yellow).withBold(),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, remove: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *WatchList) ?Request {
        return rows.take(&self.request);
    }

    fn total(self: WatchList) usize {
        return self.watches.len + 1;
    }

    /// Enter edits a watch or adds one on the last row, `n` adds one from
    /// anywhere, and `x` or Delete removes it.
    pub fn handleKey(self: *WatchList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.request = .add;
            return true;
        }
        const at = @min(self.selected, self.watches.len);
        const on_watch = at < self.watches.len;
        if (key.is(.enter)) {
            self.request = if (on_watch) .{ .edit = at } else .add;
        } else if (on_watch and (key.matches('x', .{}) or key.is(.delete))) {
            self.request = .{ .remove = at };
        } else return rows.handleKey(self, key, self.total(), area.height);
        return true;
    }

    /// A click selects (or adds on the last row), a double click edits, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *WatchList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.total());
        if (hit == .row) {
            if (hit.row == self.watches.len) {
                self.request = .add;
            } else if (event.clicks == 2) {
                self.request = .{ .edit = hit.row };
            }
        }
        return hit != .none;
    }

    pub fn render(self: WatchList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const exprs = rows.widest(self.watches, "expr", area.width / 3);
        const at = @min(self.selected, self.watches.len);
        var it = rows.visible(self, self.total(), area);
        while (it.next()) |row| {
            const base = rows.start(self, row.rect, row.index == at, buf);
            const meta = self.meta_style.over(base);
            if (row.index == self.watches.len) {
                rows.cut(row.rect, "+ watch", meta, buf);
                continue;
            }
            const w = self.watches[row.index];
            const mark, const mark_st = if (w.is_error)
                .{ "! ", self.danger_style.over(base) }
            else if (w.changed)
                .{ "* ", self.changed_style.over(base) }
            else
                .{ "  ", meta };
            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.column(rest, w.expr, exprs, self.key_style.over(base), buf);
            rest = rows.left(rest, "= ", meta, buf);
            if (w.type_name.len > 0) rest = rows.right(rest, w.type_name, 8, meta, buf);
            const val_st = if (w.is_error) self.danger_style.over(base) else if (w.changed) self.changed_style.over(base) else base;
            rows.cut(rest, w.value, val_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "changed values, errors and adding watches" {
    var list: WatchList = .{ .watches = &.{
        .{ .expr = "tables.open", .value = "12", .type_name = "usize", .changed = true },
        .{ .expr = "head.next.id", .value = "null dereference", .is_error = true },
    } };
    try expectRender(testing.allocator, 44, 3, list,
        \\* tables.open  = 12                    usize
        \\! head.next.id = null dereference
        \\+ watch
    );
    const area: Rect = .init(0, 0, 44, 3);
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(WatchList.Request{ .edit = 0 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'n' } }, area));
    try testing.expectEqual(WatchList.Request.add, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, list, "*");
}
