//! `ModbusRegisters`: Modbus RTU/TCP coils, discrete inputs, input registers,
//! and holding registers inspector decoding engineering units and endianness.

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

pub const ModbusTableKind = enum {
    coil_0x,
    discrete_1x,
    input_3x,
    holding_4x,
};

pub const ModbusEndianKind = enum {
    be_abcd,
    le_dcba,
    mid_badc,
};

pub const ModbusRegisterRow = struct {
    table: ModbusTableKind = .holding_4x,
    reg_addr: u16 = 40001,
    name: []const u8,
    raw_hex: []const u8,
    scaled_val: []const u8,
    endian: ModbusEndianKind = .be_abcd,
    crc_err: bool = false,
};

pub const ModbusRegisters = struct {
    slave_title: []const u8 = "Modbus RTU/TCP (unit #1)",
    registers: []const ModbusRegisterRow = &.{},
    selected: usize = 0,
    write_reg_requested: ?usize = null,
    show_raw_hex: bool = true,
    show_endian: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Modbus registers polled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green).withBold(),
    holding_info_style: Style = Style.default.withFg(.cyan),
    coil_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crc_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tableTag(t: ModbusTableKind) []const u8 {
        return switch (t) {
            .coil_0x => "0x",
            .discrete_1x => "1x",
            .input_3x => "3x",
            .holding_4x => "4x",
        };
    }

    pub fn endianTag(e: ModbusEndianKind) []const u8 {
        return switch (e) {
            .be_abcd => "BE",
            .le_dcba => "LE",
            .mid_badc => "WS",
        };
    }

    pub fn crcErrorCount(self: ModbusRegisters) usize {
        var count: usize = 0;
        for (self.registers) |rg| {
            if (rg.crc_err) count += 1;
        }
        return count;
    }

    pub fn takeWriteReg(self: *ModbusRegisters) ?usize {
        const req = self.write_reg_requested;
        self.write_reg_requested = null;
        return req;
    }

    pub fn handleKey(self: *ModbusRegisters, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('x', .{})) {
            self.show_raw_hex = !self.show_raw_hex;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_endian = !self.show_endian;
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
        if (key.is(.enter) or key.matches('w', .{})) {
            self.write_reg_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ModbusRegisters, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.write_reg_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ModbusRegisters, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.registers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.valid_success_style.over(self.style);
        const hld_st = self.holding_info_style.over(self.style);
        const cl_st = self.coil_warning_style.over(self.style);
        const crc_st = self.crc_danger_style.over(self.style);
        const errs = self.crcErrorCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} regs ({d} crc)",
                .{ n, errs },
                if (errs > 0) crc_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.slave_title, self.header_style.over(self.style), buf);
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

            const t_st = switch (rg.table) {
                .coil_0x, .discrete_1x => cl_st,
                .input_3x, .holding_4x => hld_st,
            };
            const val_st = if (rg.crc_err) crc_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                6,
                " ={s}{s}",
                .{ rg.scaled_val, if (rg.crc_err) "!" else "" },
                val_st,
                buf,
            );

            if (self.show_endian) {
                rem = rows.rightFmt(rem, 4, " {s}", .{endianTag(rg.endian)}, meta, buf);
            }

            if (self.show_raw_hex and rg.raw_hex.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{rg.raw_hex}, hld_st, buf);
            }

            rem = rows.left(rem, tableTag(rg.table), t_st, buf);
            var rbuf: [10]u8 = undefined;
            const rstr = std.fmt.bufPrint(&rbuf, ":{d} ", .{rg.reg_addr}) catch " ";
            rem = rows.left(rem, rstr, meta, buf);

            rows.cut(
                rem,
                rg.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "modbus registers flags crc errors and toggles raw hex and endianness" {
    var mr: ModbusRegisters = .{
        .registers = &.{
            .{ .table = .holding_4x, .reg_addr = 40010, .name = "oven_setpoint", .raw_hex = "0x08CA", .scaled_val = "225.0C" },
            .{ .table = .input_3x, .reg_addr = 30004, .name = "chiller_bar", .raw_hex = "0x0192", .scaled_val = "4.02bar", .endian = .mid_badc, .crc_err = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), mr.crcErrorCount());
    try testing.expect(mr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mr.selected);
    try testing.expect(mr.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mr.takeWriteReg());
    try testing.expect(mr.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expect(!mr.show_raw_hex);
    try testing.expect(mr.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!mr.show_endian);
    try testing.expect(mr.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), mr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mr, "");
    try expectRender(testing.allocator, 1, 1, ModbusRegisters{}, "N");
}
