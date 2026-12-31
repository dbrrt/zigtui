//! `CarbonFootprintCard`: regional workload power (`kWh`) and grid carbon
//! intensity (`gCO2eq/kWh`) breakdown with low-carbon batch window hint.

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

pub const RegionCarbonRow = struct {
    region_code: []const u8,
    power_kwh: u32 = 420,
    intensity_gco2: u16 = 85,
    low_carbon_window: []const u8 = "02-06Z",
};

pub const CarbonFootprintCard = struct {
    card_title: []const u8 = "Grid Carbon Telemetry",
    high_intensity_gco2: u16 = 300,
    regions: []const RegionCarbonRow = &.{},
    selected: usize = 0,
    shift_requested: ?usize = null,
    show_kwh: bool = true,
    show_windows: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No regional carbon telemetry",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green).withBold(),
    moderate_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    dirty_danger_style: Style = Style.default.withFg(.red).withBold(),
    window_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalEmissionsKg(self: CarbonFootprintCard) u64 {
        var grams: u64 = 0;
        for (self.regions) |rg| {
            grams +|= @as(u64, rg.power_kwh) * @as(u64, rg.intensity_gco2);
        }
        return grams / 1000;
    }

    pub fn takeShift(self: *CarbonFootprintCard) ?usize {
        const s = self.shift_requested;
        self.shift_requested = null;
        return s;
    }

    pub fn handleKey(self: *CarbonFootprintCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_kwh = !self.show_kwh;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_windows = !self.show_windows;
            return true;
        }
        const n = self.regions.len;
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
            self.shift_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CarbonFootprintCard, event: MouseEvent, area: Rect) bool {
        const n = self.regions.len;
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
            if (next == cur) self.shift_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CarbonFootprintCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.regions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cln_st = self.clean_success_style.over(self.style);
        const mod_st = self.moderate_warning_style.over(self.style);
        const drt_st = self.dirty_danger_style.over(self.style);
        const win_st = self.window_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} kgCO2e/d",
                .{self.totalEmissionsKg()},
                cln_st,
                buf,
            );
            rows.cut(hdr, self.card_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rg = self.regions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_dirty = rg.intensity_gco2 >= self.high_intensity_gco2;
            const is_low = rg.intensity_gco2 < 120;
            const row_st = if (is_dirty) drt_st else if (is_low) cln_st else mod_st;
            const badge = if (is_dirty) "[!HIGH] " else if (is_low) "[✓LOW]  " else "[~MED]  ";

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_windows) {
                rem = rows.rightFmt(rem, 6, " win:{s}", .{rg.low_carbon_window}, win_st, buf);
            }
            if (self.show_kwh) {
                rem = rows.rightFmt(rem, 6, " {d}kWh", .{rg.power_kwh}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d}g/kWh", .{rg.intensity_gco2}, row_st, buf);

            rem = rows.left(rem, badge, row_st, buf);
            rows.cut(
                rem,
                rg.region_code,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "carbon footprint card computes daily kgco2e and emits batch shift request" {
    var cf: CarbonFootprintCard = .{
        .regions = &.{
            .{ .region_code = "eu-north-1 (hydro)", .power_kwh = 500, .intensity_gco2 = 30, .low_carbon_window = "all-day" },
            .{ .region_code = "us-east-1 (batch)", .power_kwh = 400, .intensity_gco2 = 360, .low_carbon_window = "03-07Z" },
        },
    };
    try testing.expectEqual(@as(u64, 159), cf.totalEmissionsKg());
    try testing.expect(cf.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cf.selected);
    try testing.expect(cf.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cf.takeShift());
    try testing.expect(cf.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!cf.show_kwh);
    try testing.expect(cf.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!cf.show_windows);
    try testing.expect(cf.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cf.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cf.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cf, "");
    try expectRender(testing.allocator, 1, 1, CarbonFootprintCard{}, "N");
}
