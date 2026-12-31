//! `ColumnProfiler`: result-set column summary table showing `null %`,
//! distinct cardinality, min..max range, and mini completeness bar.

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

pub const ColumnProfileRow = struct {
    column_name: []const u8,
    sql_type: []const u8 = "numeric",
    null_pct: u8 = 0,
    distinct_label: []const u8 = "1.4k",
    range_summary: []const u8 = "4..180",
};

pub const ColumnProfiler = struct {
    result_title: []const u8 = "Column Profile (10,000 rows)",
    warn_null_pct: u8 = 20,
    columns: []const ColumnProfileRow = &.{},
    selected: usize = 0,
    drilldown_requested: ?usize = null,
    show_ranges: bool = true,
    show_distinct: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No result columns to profile",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dense_success_style: Style = Style.default.withFg(.green),
    sparse_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn sparseColumnCount(self: ColumnProfiler) usize {
        var count: usize = 0;
        for (self.columns) |cl| {
            if (cl.null_pct >= self.warn_null_pct) count += 1;
        }
        return count;
    }

    pub fn takeDrilldown(self: *ColumnProfiler) ?usize {
        const d = self.drilldown_requested;
        self.drilldown_requested = null;
        return d;
    }

    pub fn handleKey(self: *ColumnProfiler, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_ranges = !self.show_ranges;
            return true;
        }
        if (key.matches('u', .{})) {
            self.show_distinct = !self.show_distinct;
            return true;
        }
        const n = self.columns.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.drilldown_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ColumnProfiler, event: MouseEvent, area: Rect) bool {
        const n = self.columns.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.drilldown_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ColumnProfiler, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.columns.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.dense_success_style.over(self.style);
        const spr_st = self.sparse_warning_style.over(self.style);
        const typ_st = self.type_info_style.over(self.style);
        const sparse = self.sparseColumnCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} cols · {d} sparse",
                .{ n, sparse },
                if (sparse > 0) spr_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.result_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cl = self.columns[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const npct = std.math.clamp(cl.null_pct, 0, 100);
            const is_sparse = npct >= self.warn_null_pct;
            const row_st = if (is_sparse) spr_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " null:{d}%", .{npct}, row_st, buf);
            if (self.show_ranges) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{cl.range_summary}, meta, buf);
            }
            if (self.show_distinct) {
                rem = rows.rightFmt(rem, 6, " ~{s}u", .{cl.distinct_label}, typ_st, buf);
            }

            var tbuf: [20]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "({s}) ", .{cl.sql_type}) catch "";
            rem = rows.left(rem, ttxt, typ_st, buf);
            rows.cut(
                rem,
                cl.column_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "column profiler counts sparse columns and toggles ranges and distinct" {
    var cp: ColumnProfiler = .{
        .columns = &.{
            .{ .column_name = "ticket_total_eur", .sql_type = "numeric", .null_pct = 0, .distinct_label = "3.2k", .range_summary = "6..420" },
            .{ .column_name = "sommelier_note", .sql_type = "text", .null_pct = 68, .distinct_label = "410", .range_summary = "a..z" },
        },
    };
    try testing.expectEqual(@as(usize, 1), cp.sparseColumnCount());
    try testing.expect(cp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cp.selected);
    try testing.expect(cp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cp.takeDrilldown());
    try testing.expect(cp.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!cp.show_ranges);
    try testing.expect(cp.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!cp.show_distinct);
    try testing.expect(cp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cp, "");
    try expectRender(testing.allocator, 1, 1, ColumnProfiler{}, "N");
}
