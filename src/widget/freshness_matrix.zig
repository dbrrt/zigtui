//! `FreshnessMatrix`: source and mart tables ranked by last-loaded age against
//! expected cadence and staleness SLA threshold (`FRESH` / `WARN` / `STALE`).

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

pub const TableFreshnessState = enum {
    fresh,
    approaching_sla,
    stale_breach,
};

pub const TableFreshnessRow = struct {
    table_name: []const u8,
    age_label: []const u8 = "12m",
    sla_label: []const u8 = "60m",
    cadence_tag: []const u8 = "15m",
    state: TableFreshnessState = .fresh,
};

pub const FreshnessMatrix = struct {
    title: []const u8 = "Source & Mart Freshness",
    tables: []const TableFreshnessRow = &.{},
    selected: usize = 0,
    refresh_requested: ?usize = null,
    show_sla: bool = true,
    show_cadence: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No tables monitored for freshness",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fresh_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    cadence_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn staleCount(self: FreshnessMatrix) usize {
        var count: usize = 0;
        for (self.tables) |tb| {
            if (tb.state == .stale_breach) count += 1;
        }
        return count;
    }

    pub fn takeRefresh(self: *FreshnessMatrix) ?usize {
        const r = self.refresh_requested;
        self.refresh_requested = null;
        return r;
    }

    pub fn handleKey(self: *FreshnessMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_sla = !self.show_sla;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_cadence = !self.show_cadence;
            return true;
        }
        const n = self.tables.len;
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
            self.refresh_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FreshnessMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.tables.len;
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
            if (next == cur) self.refresh_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FreshnessMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tables.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.fresh_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const stl_st = self.stale_danger_style.over(self.style);
        const cad_st = self.cadence_info_style.over(self.style);
        const stales = self.staleCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} tables · {d} stale",
                .{ n, stales },
                if (stales > 0) stl_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tb = self.tables[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (tb.state) {
                .fresh => ok_st,
                .approaching_sla => wrn_st,
                .stale_breach => stl_st,
            };
            const s_tag = switch (tb.state) {
                .fresh => "[✓OK]    ",
                .approaching_sla => "[▲WARN]  ",
                .stale_breach => "[!STALE] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{tb.age_label}, s_st, buf);
            if (self.show_sla) {
                rem = rows.rightFmt(rem, 6, " sla<{s}", .{tb.sla_label}, meta, buf);
            }
            if (self.show_cadence) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{tb.cadence_tag}, cad_st, buf);
            }

            rem = rows.left(rem, s_tag, s_st, buf);
            rows.cut(
                rem,
                tb.table_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "freshness matrix counts stale sla breaches and requests refresh" {
    var fm: FreshnessMatrix = .{
        .tables = &.{
            .{ .table_name = "raw.pos_orders", .age_label = "3m", .sla_label = "15m", .cadence_tag = "5m", .state = .fresh },
            .{ .table_name = "raw.supplier_invoices", .age_label = "7h40m", .sla_label = "4h", .cadence_tag = "1h", .state = .stale_breach },
        },
    };
    try testing.expectEqual(@as(usize, 1), fm.staleCount());
    try testing.expect(fm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fm.selected);
    try testing.expect(fm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), fm.takeRefresh());
    try testing.expect(fm.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!fm.show_sla);
    try testing.expect(fm.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!fm.show_cadence);
    try testing.expect(fm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), fm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fm, "");
    try expectRender(testing.allocator, 1, 1, FreshnessMatrix{}, "N");
}
