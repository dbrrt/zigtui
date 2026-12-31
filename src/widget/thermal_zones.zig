//! `ThermalZones`: chassis thermal zones, trip-point thresholds, thermal
//! throttling alerts, and fan PWM duty-cycle telemetry.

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

pub const ThermalState = enum {
    cool,
    warm_trip,
    throttling,
};

pub const ThermalZoneRow = struct {
    zone_name: []const u8,
    temp_c: i16 = 40,
    trip_c: i16 = 85,
    fan_rpm: u16 = 0,
    pwm_pct: u8 = 0,
    state: ThermalState = .cool,
};

pub const ThermalZones = struct {
    title: []const u8 = "Thermal Zones & Fan PWM",
    zones: []const ThermalZoneRow = &.{},
    selected: usize = 0,
    boost_fan_requested: ?usize = null,
    show_trip: bool = true,
    show_fan_pwm: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No thermal zones exposed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cool_success_style: Style = Style.default.withFg(.green).withBold(),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    throttle_danger_style: Style = Style.default.withFg(.red).withBold(),
    pwm_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: ThermalState) []const u8 {
        return switch (st) {
            .cool => "COOL ",
            .warm_trip => "WARM ",
            .throttling => "THROT",
        };
    }

    pub fn hotCount(self: ThermalZones) usize {
        var count: usize = 0;
        for (self.zones) |z| {
            if (z.state != .cool or z.temp_c >= z.trip_c) count += 1;
        }
        return count;
    }

    pub fn takeFanBoost(self: *ThermalZones) ?usize {
        const req = self.boost_fan_requested;
        self.boost_fan_requested = null;
        return req;
    }

    pub fn handleKey(self: *ThermalZones, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_trip = !self.show_trip;
            return true;
        }
        if (key.matches('f', .{})) {
            self.show_fan_pwm = !self.show_fan_pwm;
            return true;
        }
        const n = self.zones.len;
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
        if (key.is(.enter) or key.matches('b', .{})) {
            self.boost_fan_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ThermalZones, event: MouseEvent, area: Rect) bool {
        const n = self.zones.len;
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
            if (next == cur) self.boost_fan_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ThermalZones, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.zones.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cool_st = self.cool_success_style.over(self.style);
        const warm_st = self.warm_warning_style.over(self.style);
        const throt_st = self.throttle_danger_style.over(self.style);
        const pwm_st = self.pwm_info_style.over(self.style);
        const hot = self.hotCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} hot",
                .{ hot, n },
                if (hot > 0) throt_st else cool_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) curTop(sel, vis) else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const z = self.zones[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (z.state) {
                .cool => cool_st,
                .warm_trip => warm_st,
                .throttling => throt_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{stateBadge(z.state)}, s_st, buf);

            if (self.show_fan_pwm) {
                const pct: u8 = @min(z.pwm_pct, 100);
                rem = rows.rightFmt(rem, 6, " {d}rpm/{d}%", .{ z.fan_rpm, pct }, pwm_st, buf);
            }

            if (self.show_trip) {
                rem = rows.rightFmt(rem, 6, " {d}/{d}C", .{ z.temp_c, z.trip_c }, s_st, buf);
            } else {
                rem = rows.rightFmt(rem, 6, " {d}C", .{z.temp_c}, s_st, buf);
            }

            rows.cut(
                rem,
                z.zone_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }

    fn curTop(sel: usize, vis: usize) usize {
        return sel - vis + 1;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "thermal zones counts hot sensors and toggles trip and fan pwm" {
    var tz: ThermalZones = .{
        .zones = &.{
            .{ .zone_name = "x86_pkg_temp", .temp_c = 89, .trip_c = 95, .fan_rpm = 3800, .pwm_pct = 92, .state = .throttling },
            .{ .zone_name = "nvme_composite", .temp_c = 44, .trip_c = 75, .fan_rpm = 1400, .pwm_pct = 35, .state = .cool },
        },
    };
    try testing.expectEqual(@as(usize, 1), tz.hotCount());
    try testing.expect(tz.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tz.selected);
    try testing.expect(tz.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), tz.takeFanBoost());
    try testing.expect(tz.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!tz.show_trip);
    try testing.expect(tz.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!tz.show_fan_pwm);
    try testing.expect(tz.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), tz.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    tz.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, tz, "");
    try expectRender(testing.allocator, 1, 1, ThermalZones{}, "N");
}
