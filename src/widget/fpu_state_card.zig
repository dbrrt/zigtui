//! `FpuStateCard`: floating-point control/status flags (`NaN`, `denorm`,
//! `overflow`, rounding mode) and scalar FP register table.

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

pub const FpRoundingMode = enum(u8) {
    nearest_even = 0,
    toward_zero = 1,
    down_neg_inf = 2,
    up_pos_inf = 3,
};

pub const FpScalarReg = struct {
    name: []const u8,
    value: f64 = 0.0,
    hex_bits: u64 = 0,
    dirty: bool = false,
};

pub const FpuStateCard = struct {
    title: []const u8 = "FPCR / MXCSR",
    rounding: FpRoundingMode = .nearest_even,
    flag_invalid: bool = false,
    flag_denorm: bool = false,
    flag_div_zero: bool = false,
    flag_overflow: bool = false,
    flag_underflow: bool = false,
    flag_inexact: bool = false,
    registers: []const FpScalarReg = &.{},
    selected: usize = 0,
    clear_requested: bool = false,
    show_flags: bool = true,
    show_hex: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    raised_danger_style: Style = Style.default.withFg(.red).withBold(),
    clean_muted_style: Style = Style.default.withDim(),
    round_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    reg_info_style: Style = Style.default.withFg(.cyan).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn roundingLabel(r: FpRoundingMode) []const u8 {
        return switch (r) {
            .nearest_even => "RNE (nearest)",
            .toward_zero => "RTZ (zero)",
            .down_neg_inf => "RDN (-inf)",
            .up_pos_inf => "RUP (+inf)",
        };
    }

    pub fn raisedCount(self: FpuStateCard) u8 {
        return @as(u8, @intFromBool(self.flag_invalid)) +
            @as(u8, @intFromBool(self.flag_denorm)) +
            @as(u8, @intFromBool(self.flag_div_zero)) +
            @as(u8, @intFromBool(self.flag_overflow)) +
            @as(u8, @intFromBool(self.flag_underflow)) +
            @as(u8, @intFromBool(self.flag_inexact));
    }

    pub fn takeClear(self: *FpuStateCard) bool {
        const c = self.clear_requested;
        self.clear_requested = false;
        return c;
    }

    fn fmtScalar(out: []u8, val: f64) []const u8 {
        if (std.math.isNan(val)) return "NaN";
        if (std.math.isInf(val)) return if (val < 0) "-Inf" else "+Inf";
        const av = @abs(val);
        if (av >= 1e6 or (av > 0.0 and av < 1e-4)) {
            return std.fmt.bufPrint(out, "{e:.4}", .{val}) catch "";
        }
        return std.fmt.bufPrint(out, "{d:.6}", .{val}) catch "";
    }

    pub fn handleKey(self: *FpuStateCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_flags = !self.show_flags;
            return true;
        }
        if (key.matches('x', .{})) {
            self.show_hex = !self.show_hex;
            return true;
        }
        if (key.matches('c', .{})) {
            self.clear_requested = true;
            return true;
        }
        const n = self.registers.len;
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
        return false;
    }

    pub fn handleMouse(self: *FpuStateCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const n = self.registers.len;
        if (n > 0) {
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
                const top_rows: u16 = @min(
                    area.height,
                    @as(u16, @intFromBool(self.show_header)) + @as(u16, @intFromBool(self.show_flags)),
                );
                const body = rows.below(area, top_rows);
                if (!body.isEmpty() and body.contains(event.position())) {
                    const vis: usize = body.height;
                    const top: usize = if (cur >= vis) cur - vis + 1 else 0;
                    self.selected = @min(top + (event.row - body.y), n - 1);
                    return true;
                }
            }
        }
        if (event.isLeft(.press)) {
            self.clear_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: FpuStateCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const rsd_st = self.raised_danger_style.over(self.style);
        const cln_st = self.clean_muted_style.over(self.style);
        const rnd_st = self.round_accent_style.over(self.style);
        const reg_st = self.reg_info_style.over(self.style);
        const drt_st = self.dirty_warning_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and cur_y < area.height) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(hdr, 6, "[{s}]", .{roundingLabel(self.rounding)}, rnd_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_flags and cur_y < area.height) {
            var fr = rows.rowRect(area, cur_y);
            fr = rows.left(fr, "  Flags: ", meta, buf);
            const items = [_]struct { on: bool, hi: []const u8, lo: []const u8 }{
                .{ .on = self.flag_invalid, .hi = "[!NAN] ", .lo = "[·nan] " },
                .{ .on = self.flag_denorm, .hi = "[!DEN] ", .lo = "[·den] " },
                .{ .on = self.flag_div_zero, .hi = "[!DVZ] ", .lo = "[·dvz] " },
                .{ .on = self.flag_overflow, .hi = "[!OVF] ", .lo = "[·ovf] " },
                .{ .on = self.flag_underflow, .hi = "[!UDF] ", .lo = "[·udf] " },
                .{ .on = self.flag_inexact, .hi = "[!INX]", .lo = "[·inx]" },
            };
            for (items) |it| {
                fr = rows.left(fr, if (it.on) it.hi else it.lo, if (it.on) rsd_st else cln_st, buf);
            }
            cur_y += 1;
        }

        const n = self.registers.len;
        if (n == 0 or cur_y >= area.height) return;

        const body = rows.below(area, cur_y);
        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rg = self.registers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_hex) {
                rem = rows.rightFmt(rem, 4, " 0x{x:0>16}", .{rg.hex_bits}, meta, buf);
            }

            var nbuf: [16]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<5}", .{rg.name}) catch rg.name;
            rem = rows.left(rem, ntxt, if (is_sel) self.selected_style.over(self.style) else reg_st, buf);
            rem = rows.left(rem, if (rg.dirty) "* " else "  ", drt_st, buf);

            var vbuf: [32]u8 = undefined;
            const vtxt = fmtScalar(&vbuf, rg.value);
            rows.cut(
                rem,
                vtxt,
                if (rg.dirty) drt_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "fpu state card counts raised exception flags and formats IEEE-754 registers" {
    var fc: FpuStateCard = .{
        .flag_invalid = true,
        .flag_inexact = true,
        .registers = &.{
            .{ .name = "d0", .value = 62.5, .hex_bits = 0x404f400000000000, .dirty = true },
            .{ .name = "d1", .value = std.math.nan(f64), .hex_bits = 0x7ff8000000000000, .dirty = true },
        },
    };
    try testing.expectEqual(@as(u8, 2), fc.raisedCount());
    try testing.expect(fc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fc.selected);
    try testing.expect(fc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(fc.takeClear());
    try testing.expect(fc.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expect(!fc.show_hex);
    try testing.expect(fc.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), fc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    fc.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, fc, "");
    try expectRender(testing.allocator, 1, 1, FpuStateCard{}, "F");
}
