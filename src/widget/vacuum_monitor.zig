//! `VacuumMonitor`: database table dead-tuple ratio, bloat size, vacuum state,
//! and last analyze age with manual vacuum trigger.

const bars = @import("../bars.zig");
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

pub const VacuumTable = struct {
    name: []const u8,
    dead_ratio: f64 = 0,
    bloat_bytes: u64 = 0,
    analyze_age_ms: u64 = 0,
    vacuuming: bool = false,
};

pub const VacuumMonitor = struct {
    tables: []const VacuumTable = &.{},
    warn_ratio: f64 = 0.15,
    show_header: bool = true,
    show_analyze_age: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    vacuum_requested: ?usize = null,
    empty_text: []const u8 = "No tables tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    bloat_warning_style: Style = Style.default.withFg(.yellow),
    critical_danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Table index requested for manual `VACUUM ANALYZE`, once.
    pub fn takeVacuumRequest(self: *VacuumMonitor) ?usize {
        return rows.take(&self.vacuum_requested);
    }

    fn bodyArea(self: VacuumMonitor, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// `v`/Enter triggers a vacuum request on the selected table.
    pub fn handleKey(self: *VacuumMonitor, key: Key, area: Rect) bool {
        if (!self.focused or self.tables.len == 0) return false;
        if (key.matches('v', .{}) or key.is(.enter)) {
            self.vacuum_requested = @min(self.selected, self.tables.len - 1);
            return true;
        }
        return rows.handleKey(self, key, self.tables.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *VacuumMonitor, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "vacuum_requested", self.bodyArea(area), self.tables.len);
    }

    fn cleanRatio(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    pub fn render(self: VacuumMonitor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var total_bloat: u64 = 0;
            var active_n: usize = 0;
            for (self.tables) |t| {
                total_bloat +|= @min(t.bloat_bytes, 1_000_000_000_000_000);
                active_n += @intFromBool(t.vacuuming);
            }
            var b_buf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 8, "{s} bloat", .{format.size(total_bloat, &b_buf)}, meta, buf);
            if (active_n > 0) {
                hdr = rows.rightFmt(hdr, 8, "{d} running", .{active_n}, self.active_accent_style.over(self.style), buf);
            }
            rows.cut(hdr, "vacuum monitor", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.tables.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const warn = if (std.math.isFinite(self.warn_ratio) and self.warn_ratio > 0) @min(self.warn_ratio, 0.9) else 0.15;
        const name_w = @max(@as(u16, 6), rows.widest(self.tables, "name", @min(@as(u16, 16), body.width / 3)));
        var it = rows.visible(self, self.tables.len, body);
        while (it.next()) |row| {
            const tbl = self.tables[row.index];
            const current = row.index == @min(self.selected, self.tables.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const track = self.unfilled_style.over(base);

            const ratio = cleanRatio(tbl.dead_ratio);
            const glyph: []const u8, const st = if (tbl.vacuuming)
                .{ "↻ ", self.active_accent_style.over(base) }
            else if (ratio >= warn * 2.0)
                .{ "! ", self.critical_danger_style.over(base) }
            else if (ratio >= warn)
                .{ "~ ", self.bloat_warning_style.over(base) }
            else
                .{ "· ", self.clean_success_style.over(base) };

            var rest = rows.left(row.rect, glyph, st, buf);
            rest = rows.column(rest, tbl.name, @min(name_w, rest.width), base, buf);

            if (self.show_analyze_age and tbl.analyze_age_ms > 0) {
                var a_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(@min(tbl.analyze_age_ms, 1_000_000_000_000), &a_buf), 8, row_meta, buf);
            }

            var s_buf: [32]u8 = undefined;
            rest = rows.right(rest, format.size(@min(tbl.bloat_bytes, 1_000_000_000_000_000), &s_buf), 6, row_meta, buf);
            rest = rows.rightFmt(rest, 4, "{d:.0}%", .{ratio * 100.0}, st, buf);

            if (!rest.isEmpty()) {
                buf.fill(rest, "·", track);
                const eighths: u32 = @as(u32, rest.width) * 8;
                const fill: u32 = @intFromFloat(@round(ratio * @as(f64, @floatFromInt(eighths))));
                if (fill > 0) bars.draw(buf, rest, .right, 0, fill, st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "vacuum monitor renders dead tuple bars, bloat sizes and emits vacuum request" {
    var vm: VacuumMonitor = .{
        .tables = &.{
            .{ .name = "orders", .dead_ratio = 0.35, .bloat_bytes = 64 * 1024 * 1024, .analyze_age_ms = 120_000, .vacuuming = true },
            .{ .name = "receipts", .dead_ratio = 0.05, .bloat_bytes = 2 * 1024 * 1024, .analyze_age_ms = 45_000 },
        },
    };
    try expectRender(
        testing.allocator,
        46,
        3,
        vm,
        \\vacuum monitor          1 running 66 MiB bloat
        \\↻ orders   ██████··········· 35% 64 MiB 2m 00s
        \\· receipts █··················· 5% 2.0 MiB 45s
        ,
    );
    const area: Rect = .init(0, 0, 46, 3);
    try testing.expect(vm.handleKey(.{ .code = .{ .char = 'v' } }, area));
    try testing.expectEqual(@as(usize, 0), vm.takeVacuumRequest().?);
    try expectRender(testing.allocator, 0, 0, vm, "");
    try expectRender(testing.allocator, 1, 1, VacuumMonitor{}, "N");
}
