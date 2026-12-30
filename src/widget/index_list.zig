//! `IndexList`: the indexes on a database table, with their columns, disk size
//! and whether queries ever use them.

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

pub const TableIndex = struct {
    name: []const u8,
    columns: []const u8,
    kind: enum { primary, unique, index, partial } = .index,
    bytes: u64 = 0,
    scans: u64 = 0,
};

pub const IndexList = struct {
    indexes: []const TableIndex = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.yellow).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, drop: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *IndexList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects an index, and `x` or Delete asks to drop a non-primary
    /// index.
    pub fn handleKey(self: *IndexList, key: Key, area: Rect) bool {
        const n = self.indexes.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('x', .{}) or key.is(.delete)) {
            if (self.indexes[at].kind == .primary) return false;
            self.request = .{ .drop = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *IndexList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.indexes.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    pub fn render(self: IndexList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.indexes.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.indexes, "name", area.width / 3);
        var it = rows.visible(self, self.indexes.len, area);
        while (it.next()) |row| {
            const idx = self.indexes[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.indexes.len - 1), buf);
            const meta = self.meta_style.over(base);
            const tag, const tag_st = switch (idx.kind) {
                .primary => .{ "pk", self.key_style.over(base) },
                .unique => .{ "uniq", self.accent_style.over(base) },
                .index => .{ "idx", meta },
                .partial => .{ "part", self.accent_style.over(base) },
            };
            var rest = rows.column(row.rect, tag, 4, tag_st, buf);
            rest = rows.column(rest, idx.name, names, base, buf);
            var sz_buf: [32]u8 = undefined;
            rest = rows.right(rest, format.size(idx.bytes, &sz_buf), 6, meta, buf);
            if (idx.scans == 0 and idx.kind != .primary and idx.kind != .unique) {
                rest = rows.right(rest, "! unused", 6, self.warning_style.over(base), buf);
            } else {
                var sc_buf: [32]u8 = undefined;
                var txt_buf: [36]u8 = undefined;
                const sc = std.fmt.bufPrint(&txt_buf, "{s}×", .{format.compact(@floatFromInt(idx.scans), &sc_buf)}) catch "";
                rest = rows.right(rest, sc, 6, meta, buf);
            }
            rows.cut(rest, idx.columns, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "primary, unique and unused indexes" {
    var list: IndexList = .{ .indexes = &.{
        .{ .name = "orders_pkey", .columns = "(id)", .kind = .primary, .bytes = 12 * 1024 * 1024, .scans = 94_000 },
        .{ .name = "orders_guest_idx", .columns = "(guest_id, placed_at)", .bytes = 48 * 1024 * 1024, .scans = 0 },
    } };
    try expectRender(testing.allocator, 56, 2, list,
        \\pk   orders_pkey      (id)                   94k× 12 MiB
        \\idx  orders_guest_idx (guest_id, placed… ! unused 48 MiB
    );
    const area: Rect = .init(0, 0, 56, 2);
    try testing.expect(!list.handleKey(.{ .code = .delete }, area));
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .delete }, area));
    try testing.expectEqual(IndexList.Request{ .drop = 1 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, list, "p");
}
