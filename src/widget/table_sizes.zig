//! `TableSizes`: database tables ranked by footprint with a stacked bar for
//! heap data (`━`), indexes (`═`), and bloat (`╌`), plus `v` to vacuum.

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

pub const TableSize = struct {
    name: []const u8,
    data_bytes: u64 = 0,
    index_bytes: u64 = 0,
    bloat_bytes: u64 = 0,
    row_count: u64 = 0,

    pub fn totalBytes(self: TableSize) u64 {
        return self.data_bytes +| self.index_bytes +| self.bloat_bytes;
    }
};

pub const TableSizes = struct {
    tables: []const TableSize = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No tables",
    focused: bool = true,
    style: Style = .{},
    data_style: Style = Style.default.withFg(.cyan),
    index_style: Style = Style.default.withFg(.blue),
    bloat_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, vacuum: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *TableSizes) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects a table, and `v` requests `VACUUM` / analyze on it.
    pub fn handleKey(self: *TableSizes, key: Key, area: Rect) bool {
        const n = self.tables.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('v', .{})) {
            self.request = .{ .vacuum = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *TableSizes, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.tables.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    fn scaleCells(part: u128, max_tot: u128, width: u16) u16 {
        if (max_tot == 0 or width == 0) return 0;
        const clamped = @min(part, max_tot);
        return @intCast(@min(@as(u128, width), (clamped * width + max_tot / 2) / max_tot));
    }

    pub fn render(self: TableSizes, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.tables.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        var max_tot: u128 = 0;
        for (self.tables) |tbl| {
            const sum: u128 = @as(u128, tbl.data_bytes) + tbl.index_bytes + tbl.bloat_bytes;
            max_tot = @max(max_tot, sum);
        }
        const names = rows.widest(self.tables, "name", area.width / 3);

        var it = rows.visible(self, self.tables.len, area);
        while (it.next()) |row| {
            const tbl = self.tables[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.tables.len - 1), buf);
            const meta = self.meta_style.over(base);

            var sz_buf: [32]u8 = undefined;
            var cnt_buf: [32]u8 = undefined;
            var rest = rows.column(row.rect, tbl.name, names, base, buf);
            rest = rows.number(rest, format.size(tbl.totalBytes(), &sz_buf), 7, base, buf);
            rest = rows.number(rest, format.compact(@floatFromInt(tbl.row_count), &cnt_buf), 4, meta, buf);
            if (rest.isEmpty()) continue;

            buf.fill(rest, "·", self.track_style.over(base));
            const d128: u128 = tbl.data_bytes;
            const di128: u128 = d128 + tbl.index_bytes;
            const tot128: u128 = di128 + tbl.bloat_bytes;

            const d_end = scaleCells(d128, max_tot, rest.width);
            const di_end = @max(d_end, scaleCells(di128, max_tot, rest.width));
            const tot_end = @max(di_end, scaleCells(tot128, max_tot, rest.width));

            if (d_end > 0) buf.fill(rows.first(rest, d_end), "━", self.data_style.over(base));
            if (di_end > d_end) buf.fill(rows.first(rows.skip(rest, d_end), di_end - d_end), "═", self.index_style.over(base));
            if (tot_end > di_end) buf.fill(rows.first(rows.skip(rest, di_end), tot_end - di_end), "╌", self.bloat_style.over(base));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "table data, index and bloat proportions and vacuum key" {
    var sizes: TableSizes = .{ .tables = &.{
        .{ .name = "orders", .data_bytes = 6 * 1024 * 1024, .index_bytes = 2 * 1024 * 1024, .bloat_bytes = 2 * 1024 * 1024, .row_count = 45_000 },
        .{ .name = "items", .data_bytes = 3 * 1024 * 1024, .index_bytes = 2 * 1024 * 1024, .row_count = 820 },
    } };
    try expectRender(testing.allocator, 40, 2, sizes,
        \\orders  10 MiB  45k ━━━━━━━━━━━━════╌╌╌╌
        \\items  5.0 MiB  820 ━━━━━━════··········
    );
    const area: Rect = .init(0, 0, 40, 2);
    try testing.expect(sizes.handleKey(.{ .code = .{ .char = 'v' } }, area));
    try testing.expectEqual(TableSizes.Request{ .vacuum = 0 }, sizes.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, sizes, "");
    try expectRender(testing.allocator, 1, 1, TableSizes{}, "N");
}
