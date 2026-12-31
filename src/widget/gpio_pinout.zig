//! `GpioPinout`: dual-row 40-pin / MCU header diagram displaying `IN`/`OUT`/
//! `PWM`/`I2C`/`SPI` pin mux modes, pull resistors, and live logic levels.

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

pub const GpioPinMode = enum {
    gpio_in,
    gpio_out,
    pwm,
    i2c,
    spi,
    power_gnd,
};

pub const GpioPullKind = enum {
    none,
    pull_up,
    pull_down,
};

pub const GpioHeaderPairRow = struct {
    left_pin: u8 = 1,
    left_name: []const u8,
    left_mode: GpioPinMode = .gpio_in,
    left_pull: GpioPullKind = .none,
    left_high: bool = false,
    right_pin: u8 = 2,
    right_name: []const u8,
    right_mode: GpioPinMode = .gpio_out,
    right_pull: GpioPullKind = .none,
    right_high: bool = false,
};

pub const GpioPinout = struct {
    title: []const u8 = "GPIO Header Pinout (J8)",
    pairs: []const GpioHeaderPairRow = &.{},
    selected: usize = 0,
    toggle_pin_requested: ?usize = null,
    show_modes: bool = true,
    show_pulls: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GPIO header pin pairs defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_success_style: Style = Style.default.withFg(.green).withBold(),
    bus_info_style: Style = Style.default.withFg(.cyan).withBold(),
    pwm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    power_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeTag(m: GpioPinMode) []const u8 {
        return switch (m) {
            .gpio_in => "IN ",
            .gpio_out => "OUT",
            .pwm => "PWM",
            .i2c => "I2C",
            .spi => "SPI",
            .power_gnd => "PWR",
        };
    }

    pub fn pullGlyph(p: GpioPullKind) []const u8 {
        return switch (p) {
            .none => "-",
            .pull_up => "▲",
            .pull_down => "▼",
        };
    }

    pub fn highPinCount(self: GpioPinout) usize {
        var count: usize = 0;
        for (self.pairs) |pr| {
            if (pr.left_high) count += 1;
            if (pr.right_high) count += 1;
        }
        return count;
    }

    pub fn takeTogglePin(self: *GpioPinout) ?usize {
        const req = self.toggle_pin_requested;
        self.toggle_pin_requested = null;
        return req;
    }

    pub fn handleKey(self: *GpioPinout, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_modes = !self.show_modes;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_pulls = !self.show_pulls;
            return true;
        }
        const n = self.pairs.len;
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
        if (key.is(.enter) or key.matches('t', .{})) {
            self.toggle_pin_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *GpioPinout, event: MouseEvent, area: Rect) bool {
        const n = self.pairs.len;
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
            if (next == cur) self.toggle_pin_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    fn modeStyle(self: GpioPinout, m: GpioPinMode, high: bool) Style {
        return switch (m) {
            .power_gnd => self.power_danger_style.over(self.style),
            .pwm => self.pwm_warning_style.over(self.style),
            .i2c, .spi => self.bus_info_style.over(self.style),
            .gpio_in, .gpio_out => if (high)
                self.high_success_style.over(self.style)
            else
                self.meta_style.over(self.style),
        };
    }

    pub fn render(self: GpioPinout, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.pairs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hi_st = self.high_success_style.over(self.style);
        const highs = self.highPinCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} HIGH", .{highs}, hi_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pr = self.pairs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 4) continue;

            const avail: u16 = body.width - 2;
            const half: u16 = avail / 2;
            var left_rect: Rect = .init(body.x + 2, y, half, 1);
            var right_rect: Rect = .init(body.x + 2 + half, y, avail - half, 1);

            const l_st = self.modeStyle(pr.left_mode, pr.left_high);
            const r_st = self.modeStyle(pr.right_mode, pr.right_high);
            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);

            left_rect = rows.right(left_rect, if (pr.left_high) " ●" else " ▪", 2, l_st, buf);
            if (self.show_pulls) {
                left_rect = rows.right(left_rect, pullGlyph(pr.left_pull), 2, meta, buf);
            }
            if (self.show_modes) {
                left_rect = rows.rightFmt(left_rect, 2, " {s}", .{modeTag(pr.left_mode)}, l_st, buf);
            }
            var lnum_buf: [6]u8 = undefined;
            const lnum = std.fmt.bufPrint(&lnum_buf, "{d:0>2} ", .{pr.left_pin}) catch "";
            left_rect = rows.left(left_rect, lnum, meta, buf);
            rows.cut(left_rect, pr.left_name, lbl_st, buf);

            right_rect = rows.left(right_rect, "│", meta, buf);
            right_rect = rows.left(right_rect, if (pr.right_high) "● " else "▪ ", r_st, buf);
            if (self.show_modes) {
                right_rect = rows.left(right_rect, modeTag(pr.right_mode), r_st, buf);
                if (self.show_pulls) {
                    right_rect = rows.left(right_rect, pullGlyph(pr.right_pull), meta, buf);
                }
                right_rect = rows.left(right_rect, " ", meta, buf);
            } else if (self.show_pulls) {
                right_rect = rows.left(right_rect, pullGlyph(pr.right_pull), meta, buf);
                right_rect = rows.left(right_rect, " ", meta, buf);
            }
            right_rect = rows.rightFmt(right_rect, 2, " {d:0>2}", .{pr.right_pin}, meta, buf);
            rows.cut(right_rect, pr.right_name, lbl_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "gpio pinout renders dual header pins and toggles modes and pulls" {
    var gp: GpioPinout = .{
        .pairs = &.{
            .{ .left_pin = 3, .left_name = "SDA1", .left_mode = .i2c, .left_pull = .pull_up, .left_high = true, .right_pin = 4, .right_name = "5V0", .right_mode = .power_gnd, .right_high = true },
            .{ .left_pin = 11, .left_name = "GPIO17", .left_mode = .gpio_in, .left_pull = .pull_down, .right_pin = 12, .right_name = "PWM0", .right_mode = .pwm, .right_high = true },
        },
    };
    try testing.expectEqual(@as(usize, 3), gp.highPinCount());
    try testing.expect(gp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), gp.selected);
    try testing.expect(gp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), gp.takeTogglePin());
    try testing.expect(gp.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!gp.show_modes);
    try testing.expect(gp.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!gp.show_pulls);
    try testing.expect(gp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), gp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    gp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, gp, "");
    try expectRender(testing.allocator, 1, 1, GpioPinout{}, "N");
}
