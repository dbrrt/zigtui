//! `BitfieldView`: hardware or flags register breakdown showing hex value,
//! nibble-grouped binary bits, bit slices, and decoded enum names.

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

pub const BitField = struct {
    name: []const u8,
    lsb: u6 = 0,
    width: u6 = 1,
    decoded: []const u8 = "",
};

pub const BitfieldView = struct {
    register_name: []const u8 = "REG",
    value: u64 = 0,
    bit_width: u8 = 16,
    fields: []const BitField = &.{},
    show_binary: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No bitfields",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    offset_style: Style = Style.default.withDim(),
    set_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    info_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Field index chosen with Enter or double-click, once.
    pub fn takePicked(self: *BitfieldView) ?usize {
        return rows.take(&self.picked);
    }

    fn effectiveWidth(self: BitfieldView) u7 {
        return @intCast(std.math.clamp(self.bit_width, 1, 64));
    }

    fn maskedValue(self: BitfieldView) u64 {
        const w = self.effectiveWidth();
        const mask: u64 = if (w >= 64) std.math.maxInt(u64) else (@as(u64, 1) << @intCast(w)) - 1;
        return self.value & mask;
    }

    pub fn extract(self: BitfieldView, field: BitField) u64 {
        const w: u7 = @max(@as(u7, field.width), 1);
        const shifted = self.maskedValue() >> field.lsb;
        const mask: u64 = if (w >= 64) std.math.maxInt(u64) else (@as(u64, 1) << @intCast(w)) - 1;
        return shifted & mask;
    }

    fn bodyArea(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    pub fn handleKey(self: *BitfieldView, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.fields.len, bodyArea(area).height);
    }

    pub fn handleMouse(self: *BitfieldView, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", bodyArea(area), self.fields.len);
    }

    fn formatBits(val: u64, bits: u7, grouped: bool, out: *[80]u8) []const u8 {
        var pos: usize = 0;
        var b = bits;
        while (b > 0) {
            b -= 1;
            if (pos >= out.len) break;
            const bit = (val >> @intCast(b)) & 1;
            out[pos] = if (bit == 1) '1' else '0';
            pos += 1;
            if (grouped and b > 0 and (b % 4 == 0) and pos < out.len) {
                out[pos] = '_';
                pos += 1;
            }
        }
        return out[0..pos];
    }

    pub fn render(self: BitfieldView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const bw = self.effectiveWidth();
        const reg_val = self.maskedValue();

        if (area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_binary) {
                var bin_buf: [80]u8 = undefined;
                const shown_bits: u7 = @min(bw, 16);
                const bin_str = formatBits(reg_val, shown_bits, true, &bin_buf);
                hdr = rows.right(hdr, bin_str, 10, self.set_accent_style.over(self.style), buf);
            }
            const name = if (self.register_name.len > 0) self.register_name else "REG";
            var left_buf: [64]u8 = undefined;
            const hex_digits = (bw + 3) / 4;
            const hdr_text = switch (hex_digits) {
                1, 2 => std.fmt.bufPrint(&left_buf, "{s} = 0x{X:0>2}", .{ name, reg_val }) catch name,
                3, 4 => std.fmt.bufPrint(&left_buf, "{s} = 0x{X:0>4}", .{ name, reg_val }) catch name,
                5, 6, 7, 8 => std.fmt.bufPrint(&left_buf, "{s} = 0x{X:0>8}", .{ name, reg_val }) catch name,
                else => std.fmt.bufPrint(&left_buf, "{s} = 0x{X}", .{ name, reg_val }) catch name,
            };
            rows.cut(hdr, hdr_text, self.header_style.over(self.style), buf);
        }

        const body = bodyArea(area);
        if (body.isEmpty()) return;
        if (self.fields.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, self.fields.len, body);
        while (it.next()) |row| {
            const f = self.fields[row.index];
            const current = row.index == @min(self.selected, self.fields.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const fval = self.extract(f);
            const w: u7 = @max(@as(u7, f.width), 1);
            const msb: u7 = @min(@as(u7, f.lsb) + w - 1, 63);

            var range_buf: [16]u8 = undefined;
            const range = if (w == 1)
                std.fmt.bufPrint(&range_buf, "[{d}]", .{f.lsb}) catch "[0]"
            else
                std.fmt.bufPrint(&range_buf, "[{d}:{d}]", .{ msb, f.lsb }) catch "[0:0]";

            var rest = rows.column(row.rect, range, 7, self.offset_style.over(base), buf);
            if (f.decoded.len > 0) {
                rest = rows.right(rest, f.decoded, 8, self.info_style.over(base), buf);
            }
            const val_st = if (fval != 0) self.set_accent_style.over(base) else row_meta;
            if (self.show_binary and w <= 8) {
                var fbin_buf: [80]u8 = undefined;
                const fbin = formatBits(fval, w, false, &fbin_buf);
                rest = rows.rightFmt(rest, 8, "0b{s}", .{fbin}, val_st, buf);
            } else {
                rest = rows.rightFmt(rest, 8, "0x{X}", .{fval}, val_st, buf);
            }
            rows.cut(rest, f.name, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bitfield view extracts slices, binary nibbles and decoded labels" {
    const bf: BitfieldView = .{
        .register_name = "CTRL",
        .bit_width = 8,
        .value = 0b1010_0101,
        .fields = &.{
            .{ .name = "ENABLE", .lsb = 0, .width = 1, .decoded = "on" },
            .{ .name = "MODE", .lsb = 1, .width = 2, .decoded = "simmer" },
            .{ .name = "GAIN", .lsb = 4, .width = 4, .decoded = "10x" },
        },
    };
    try expectRender(
        testing.allocator,
        44,
        4,
        bf,
        \\CTRL = 0xA5                        1010_0101
        \\[0]     ENABLE                        0b1 on
        \\[2:1]   MODE                     0b10 simmer
        \\[7:4]   GAIN                      0b1010 10x
        ,
    );
    try expectRender(testing.allocator, 0, 0, bf, "");
    try expectRender(testing.allocator, 1, 1, bf, "[");
    try expectRender(testing.allocator, 1, 1, BitfieldView{}, "N");
}
