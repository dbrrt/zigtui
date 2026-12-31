//! `FlashPartitionMap`: embedded SPI NOR / MTD flash partition layout
//! (`bootloader`, `slot_a`, `slot_b`, `nvs`) with erase wear and OTA boot flag.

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

pub const FlashPartRole = enum {
    bootloader,
    ota_slot_a,
    ota_slot_b,
    nvs_env,
    filesystem,
};

pub const FlashPartitionRow = struct {
    part_name: []const u8,
    role: FlashPartRole = .ota_slot_a,
    offset_hex: []const u8 = "0x0000",
    size_kib: u32 = 1024,
    used_pct: u8 = 50,
    erase_wear_cycles: u32 = 0,
    ota_boot_active: bool = false,
};

pub const FlashPartitionMap = struct {
    chip_title: []const u8 = "SPI NOR Flash Map (16MiB MTD)",
    partitions: []const FlashPartitionRow = &.{},
    selected: usize = 0,
    set_boot_slot_requested: ?usize = null,
    show_offsets: bool = true,
    show_wear: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No flash/MTD partitions defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_slot_success_style: Style = Style.default.withFg(.green).withBold(),
    high_wear_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    boot_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn roleTag(r: FlashPartRole) []const u8 {
        return switch (r) {
            .bootloader => "BOOT",
            .ota_slot_a => "OTA0",
            .ota_slot_b => "OTA1",
            .nvs_env => "NVS ",
            .filesystem => "FS  ",
        };
    }

    pub fn activeSlotCount(self: FlashPartitionMap) usize {
        var count: usize = 0;
        for (self.partitions) |p| {
            if (p.ota_boot_active) count += 1;
        }
        return count;
    }

    pub fn takeSetBootSlot(self: *FlashPartitionMap) ?usize {
        const req = self.set_boot_slot_requested;
        self.set_boot_slot_requested = null;
        return req;
    }

    pub fn handleKey(self: *FlashPartitionMap, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_offsets = !self.show_offsets;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_wear = !self.show_wear;
            return true;
        }
        const n = self.partitions.len;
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
            self.set_boot_slot_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FlashPartitionMap, event: MouseEvent, area: Rect) bool {
        const n = self.partitions.len;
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
            if (next == cur) self.set_boot_slot_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FlashPartitionMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.partitions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_slot_success_style.over(self.style);
        const wrn_st = self.high_wear_warning_style.over(self.style);
        const bt_st = self.boot_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const actives = self.activeSlotCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} MTD ({d} boot)",
                .{ n, actives },
                if (actives > 0) act_st else bt_st,
                buf,
            );
            rows.cut(hdr, self.chip_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const bar_w: usize = 6;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.partitions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct: u8 = @min(p.used_pct, 100);
            const p_st = if (p.erase_wear_cycles >= 5000)
                wrn_st
            else if (p.ota_boot_active)
                act_st
            else
                bt_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (rem.width > bar_w + 4) {
                const filled: usize = (@as(usize, pct) * bar_w) / 100;
                const bx: u16 = rem.x + rem.width - @as(u16, @intCast(bar_w));
                var bi: usize = 0;
                while (bi < bar_w) : (bi += 1) {
                    _ = buf.setCell(
                        bx + @as(u16, @intCast(bi)),
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) p_st else trk_st,
                    );
                }
                rem.width -= @as(u16, @intCast(bar_w));
            }

            if (self.show_wear) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}K {d}e ",
                    .{ p.size_kib, p.erase_wear_cycles },
                    if (p.erase_wear_cycles >= 5000) wrn_st else meta,
                    buf,
                );
            } else {
                rem = rows.rightFmt(rem, 6, " {d}K ", .{p.size_kib}, meta, buf);
            }

            rem = rows.left(rem, if (p.ota_boot_active) "★ " else "▪ ", p_st, buf);
            rem = rows.left(rem, roleTag(p.role), p_st, buf);
            rem = rows.left(rem, " ", meta, buf);
            if (self.show_offsets and p.offset_hex.len > 0) {
                rem = rows.left(rem, p.offset_hex, meta, buf);
                rem = rows.left(rem, " ", meta, buf);
            }

            rows.cut(
                rem,
                p.part_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "flash partition map marks active ota slot and toggles offsets and wear" {
    var fpm: FlashPartitionMap = .{
        .partitions = &.{
            .{ .part_name = "slot_a", .role = .ota_slot_a, .offset_hex = "0x10000", .size_kib = 4096, .used_pct = 78, .erase_wear_cycles = 140, .ota_boot_active = true },
            .{ .part_name = "nvs_cfg", .role = .nvs_env, .offset_hex = "0x9000", .size_kib = 64, .used_pct = 62, .erase_wear_cycles = 6200 },
        },
    };
    try testing.expectEqual(@as(usize, 1), fpm.activeSlotCount());
    try testing.expect(fpm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fpm.selected);
    try testing.expect(fpm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), fpm.takeSetBootSlot());
    try testing.expect(fpm.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!fpm.show_offsets);
    try testing.expect(fpm.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!fpm.show_wear);
    try testing.expect(fpm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), fpm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fpm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fpm, "");
    try expectRender(testing.allocator, 1, 1, FlashPartitionMap{}, "N");
}
