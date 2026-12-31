//! `I2cAddressGrid`: `0x03..0x77` 7-bit I2C bus scan matrix (`i2cdetect`)
//! highlighting ACKed addresses, kernel-bound `UU` slots, and sensor part names.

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

pub const I2cSlotState = enum {
    acked,
    kernel_bound_uu,
    reserved,
    nack_timeout,
};

pub const I2cDeviceRow = struct {
    addr_hex: u8 = 0x48,
    row_grid: []const u8 = "-- 48 -- --",
    part_name: []const u8,
    bus_khz: u16 = 400,
    state: I2cSlotState = .acked,
};

pub const I2cAddressGrid = struct {
    bus_title: []const u8 = "I2C Bus Scan (i2cdetect -y 1)",
    devices: []const I2cDeviceRow = &.{},
    selected: usize = 0,
    probe_addr_requested: ?usize = null,
    show_grid_slice: bool = true,
    show_bus_khz: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No I2C addresses ACKed on bus",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ack_success_style: Style = Style.default.withFg(.green).withBold(),
    bound_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    grid_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: I2cSlotState) []const u8 {
        return switch (st) {
            .acked => "ACK",
            .kernel_bound_uu => "UU ",
            .reserved => "RSV",
            .nack_timeout => "ERR",
        };
    }

    pub fn ackedCount(self: I2cAddressGrid) usize {
        var count: usize = 0;
        for (self.devices) |d| {
            if (d.state == .acked or d.state == .kernel_bound_uu) count += 1;
        }
        return count;
    }

    pub fn takeProbeAddr(self: *I2cAddressGrid) ?usize {
        const req = self.probe_addr_requested;
        self.probe_addr_requested = null;
        return req;
    }

    pub fn handleKey(self: *I2cAddressGrid, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('g', .{})) {
            self.show_grid_slice = !self.show_grid_slice;
            return true;
        }
        if (key.matches('f', .{})) {
            self.show_bus_khz = !self.show_bus_khz;
            return true;
        }
        const n = self.devices.len;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.probe_addr_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *I2cAddressGrid, event: MouseEvent, area: Rect) bool {
        const n = self.devices.len;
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
            if (next == cur) self.probe_addr_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: I2cAddressGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.devices.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ack_st = self.ack_success_style.over(self.style);
        const bnd_st = self.bound_warning_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);
        const grd_st = self.grid_info_style.over(self.style);
        const acks = self.ackedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/117 live",
                .{acks},
                if (acks > 0) ack_st else meta,
                buf,
            );
            rows.cut(hdr, self.bus_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const d = self.devices[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (d.state) {
                .acked => ack_st,
                .kernel_bound_uu => bnd_st,
                .reserved => meta,
                .nack_timeout => err_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " [{s}]", .{stateBadge(d.state)}, s_st, buf);

            if (self.show_bus_khz) {
                rem = rows.rightFmt(rem, 6, " {d}k", .{d.bus_khz}, meta, buf);
            }

            if (self.show_grid_slice and d.row_grid.len > 0) {
                rem = rows.rightFmt(rem, 6, " |{s}|", .{d.row_grid}, grd_st, buf);
            }

            var abuf: [8]u8 = undefined;
            const astr = std.fmt.bufPrint(&abuf, "0x{X:0>2} ", .{d.addr_hex}) catch "";
            rem = rows.left(rem, astr, s_st, buf);

            rows.cut(
                rem,
                d.part_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "i2c address grid counts live addresses and toggles grid slice and khz" {
    var iag: I2cAddressGrid = .{
        .devices = &.{
            .{ .addr_hex = 0x48, .row_grid = "48 -- --", .part_name = "TMP117", .bus_khz = 400, .state = .acked },
            .{ .addr_hex = 0x68, .row_grid = "UU -- 6A", .part_name = "DS3231-RTC", .bus_khz = 100, .state = .kernel_bound_uu },
        },
    };
    try testing.expectEqual(@as(usize, 2), iag.ackedCount());
    try testing.expect(iag.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), iag.selected);
    try testing.expect(iag.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), iag.takeProbeAddr());
    try testing.expect(iag.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!iag.show_grid_slice);
    try testing.expect(iag.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!iag.show_bus_khz);
    try testing.expect(iag.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), iag.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    iag.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, iag, "");
    try expectRender(testing.allocator, 1, 1, I2cAddressGrid{}, "N");
}
