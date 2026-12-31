//! `SimdRegisters`: vector register inspector (`XMM`/`YMM`/`ZMM`/`NEON`)
//! switchable across `u8`, `i32`, `f32`, and `f64` lane views.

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

pub const SimdLaneMode = enum(u8) {
    f32x4 = 0,
    i32x4 = 1,
    f64x2 = 2,
    u8x16 = 3,
};

pub const SimdRegRow = struct {
    name: []const u8,
    f32_lanes: [4]f32 = .{ 0, 0, 0, 0 },
    i32_lanes: [4]i32 = .{ 0, 0, 0, 0 },
    f64_lanes: [2]f64 = .{ 0, 0 },
    u8_lanes: [8]u8 = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    changed_mask: u4 = 0,
};

pub const SimdRegisters = struct {
    isa_label: []const u8 = "NEON v128",
    mode: SimdLaneMode = .f32x4,
    registers: []const SimdRegRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SIMD registers available",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    changed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    mode_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    reg_info_style: Style = Style.default.withFg(.cyan).withBold(),
    zero_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeLabel(m: SimdLaneMode) []const u8 {
        return switch (m) {
            .f32x4 => "f32x4",
            .i32x4 => "i32x4",
            .f64x2 => "f64x2",
            .u8x16 => "u8x8",
        };
    }

    pub fn takeInspect(self: *SimdRegisters) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    fn fmtFloat32(out: []u8, val: f32, mark: []const u8) []const u8 {
        if (!std.math.isFinite(val)) {
            return std.fmt.bufPrint(out, "{s}NaN     ", .{mark}) catch "";
        }
        const av = @abs(val);
        if (av >= 1000.0 or (av > 0.0 and av < 0.01)) {
            return std.fmt.bufPrint(out, "{s}{e:>7.1} ", .{ mark, val }) catch "";
        }
        return std.fmt.bufPrint(out, "{s}{d:>7.2} ", .{ mark, val }) catch "";
    }

    fn fmtFloat64(out: []u8, val: f64, mark: []const u8) []const u8 {
        if (!std.math.isFinite(val)) {
            return std.fmt.bufPrint(out, "{s}NaN             ", .{mark}) catch "";
        }
        const av = @abs(val);
        if (av >= 100000.0 or (av > 0.0 and av < 0.001)) {
            return std.fmt.bufPrint(out, "{s}{e:>14.3} ", .{ mark, val }) catch "";
        }
        return std.fmt.bufPrint(out, "{s}{d:>14.4} ", .{ mark, val }) catch "";
    }

    pub fn handleKey(self: *SimdRegisters, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            const next_m: u8 = (@as(u8, @intFromEnum(self.mode)) + 1) % 4;
            self.mode = @enumFromInt(next_m);
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_deltas = !self.show_deltas;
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
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SimdRegisters, event: MouseEvent, area: Rect) bool {
        const n = self.registers.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SimdRegisters, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.registers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const chg_st = self.changed_warning_style.over(self.style);
        const mod_st = self.mode_accent_style.over(self.style);
        const reg_st = self.reg_info_style.over(self.style);
        const zro_st = self.zero_muted_style.over(self.style);
        const lbl_st = self.label_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "[lane: {s}] [m:cycle]", .{modeLabel(self.mode)}, mod_st, buf);
            rows.cut(hdr, self.isa_label, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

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
            var nbuf: [16]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<5} ", .{rg.name}) catch rg.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else reg_st,
                buf,
            );

            switch (self.mode) {
                .f32x4 => {
                    var li: u2 = 0;
                    while (true) {
                        const dirty = ((rg.changed_mask >> li) & 1) == 1;
                        const mark: []const u8 = if (self.show_deltas and dirty) "*" else " ";
                        var lbuf: [24]u8 = undefined;
                        const ltxt = fmtFloat32(&lbuf, rg.f32_lanes[li], mark);
                        const st = if (dirty) chg_st else if (rg.f32_lanes[li] == 0.0) zro_st else lbl_st;
                        rem = rows.left(rem, ltxt, st, buf);
                        if (li == 3) break;
                        li += 1;
                    }
                },
                .i32x4 => {
                    var li: u2 = 0;
                    while (true) {
                        const dirty = ((rg.changed_mask >> li) & 1) == 1;
                        const mark: []const u8 = if (self.show_deltas and dirty) "*" else " ";
                        var lbuf: [24]u8 = undefined;
                        const ltxt = std.fmt.bufPrint(&lbuf, "{s}{d:>7} ", .{ mark, rg.i32_lanes[li] }) catch "";
                        const st = if (dirty) chg_st else if (rg.i32_lanes[li] == 0) zro_st else lbl_st;
                        rem = rows.left(rem, ltxt, st, buf);
                        if (li == 3) break;
                        li += 1;
                    }
                },
                .f64x2 => {
                    var li: usize = 0;
                    while (li < 2) : (li += 1) {
                        const bit: u2 = @intCast(li);
                        const dirty = ((rg.changed_mask >> bit) & 1) == 1;
                        const mark: []const u8 = if (self.show_deltas and dirty) "*" else " ";
                        var lbuf: [28]u8 = undefined;
                        const ltxt = fmtFloat64(&lbuf, rg.f64_lanes[li], mark);
                        const st = if (dirty) chg_st else if (rg.f64_lanes[li] == 0.0) zro_st else lbl_st;
                        rem = rows.left(rem, ltxt, st, buf);
                    }
                },
                .u8x16 => {
                    var li: usize = 0;
                    while (li < 8) : (li += 1) {
                        const bit: u2 = @intCast(li / 2);
                        const dirty = ((rg.changed_mask >> bit) & 1) == 1;
                        const mark: []const u8 = if (self.show_deltas and dirty) "*" else " ";
                        var lbuf: [12]u8 = undefined;
                        const ltxt = std.fmt.bufPrint(&lbuf, "{s}{x:0>2} ", .{ mark, rg.u8_lanes[li] }) catch "";
                        const st = if (dirty) chg_st else if (rg.u8_lanes[li] == 0) zro_st else lbl_st;
                        rem = rows.left(rem, ltxt, st, buf);
                    }
                },
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "simd registers cycles lane formats and sanitizes non-finite floats" {
    var sr: SimdRegisters = .{
        .registers = &.{
            .{ .name = "v0", .f32_lanes = .{ 62.5, 63.0, std.math.nan(f32), 64.2 }, .changed_mask = 0b0101 },
            .{ .name = "v1", .f32_lanes = .{ 1.0, 0.0, 0.0, 1.0 }, .changed_mask = 0b0000 },
        },
    };
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expectEqual(SimdLaneMode.i32x4, sr.mode);
    try testing.expect(sr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sr.selected);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), sr.takeInspect());
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!sr.show_deltas);
    try testing.expect(sr.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sr.mode = .f32x4;
    sr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sr, "");
    try expectRender(testing.allocator, 1, 1, SimdRegisters{}, "N");
}
