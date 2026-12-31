//! `BluetoothDevices`: paired and discovered Bluetooth controllers and
//! peripherals showing codec/profile, RSSI dBm, battery `%`, and link toggle.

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

pub const BtLinkState = enum {
    connected,
    paired_idle,
    discovered,
};

pub const BtDeviceRow = struct {
    device_name: []const u8,
    profile_codec: []const u8 = "BLE",
    rssi_dbm: i16 = -55,
    battery_pct: u8 = 100,
    has_battery: bool = true,
    state: BtLinkState = .connected,
};

pub const BluetoothDevices = struct {
    title: []const u8 = "Bluetooth Peripherals (hci0)",
    devices: []const BtDeviceRow = &.{},
    selected: usize = 0,
    connect_toggle_requested: ?usize = null,
    show_rssi: bool = true,
    show_battery: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Bluetooth devices discovered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    connected_success_style: Style = Style.default.withFg(.green).withBold(),
    paired_info_style: Style = Style.default.withFg(.cyan),
    low_batt_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    discovered_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: BtLinkState) []const u8 {
        return switch (st) {
            .connected => "CONN",
            .paired_idle => "PAIR",
            .discovered => "SCAN",
        };
    }

    pub fn connectedCount(self: BluetoothDevices) usize {
        var count: usize = 0;
        for (self.devices) |d| {
            if (d.state == .connected) count += 1;
        }
        return count;
    }

    pub fn takeConnectToggle(self: *BluetoothDevices) ?usize {
        const req = self.connect_toggle_requested;
        self.connect_toggle_requested = null;
        return req;
    }

    pub fn handleKey(self: *BluetoothDevices, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_rssi = !self.show_rssi;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_battery = !self.show_battery;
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
        if (key.is(.enter) or key.matches('c', .{})) {
            self.connect_toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BluetoothDevices, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.connect_toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BluetoothDevices, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.devices.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const conn_st = self.connected_success_style.over(self.style);
        const pair_st = self.paired_info_style.over(self.style);
        const low_st = self.low_batt_warning_style.over(self.style);
        const scan_st = self.discovered_muted_style.over(self.style);
        const active = self.connectedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} linked",
                .{ active, n },
                if (active > 0) conn_st else pair_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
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
                .connected => conn_st,
                .paired_idle => pair_st,
                .discovered => scan_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " [{s}]", .{stateBadge(d.state)}, s_st, buf);

            if (self.show_battery and d.has_battery) {
                const bp: u8 = @min(d.battery_pct, 100);
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}%",
                    .{bp},
                    if (bp <= 20) low_st else conn_st,
                    buf,
                );
            }

            if (self.show_rssi) {
                rem = rows.rightFmt(rem, 6, " {d}dBm", .{d.rssi_dbm}, meta, buf);
            }

            if (d.profile_codec.len > 0) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{d.profile_codec}, pair_st, buf);
            }

            rem = rows.left(rem, if (d.state == .connected) "● " else "• ", s_st, buf);

            rows.cut(
                rem,
                d.device_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bluetooth devices tracks connected peripherals and toggles rssi and battery" {
    var bt: BluetoothDevices = .{
        .devices = &.{
            .{ .device_name = "Probe-Therm", .profile_codec = "BLE", .rssi_dbm = -48, .battery_pct = 18, .state = .connected },
            .{ .device_name = "Receipt-BT", .profile_codec = "SPP", .rssi_dbm = -72, .battery_pct = 85, .state = .paired_idle },
        },
    };
    try testing.expectEqual(@as(usize, 1), bt.connectedCount());
    try testing.expect(bt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bt.selected);
    try testing.expect(bt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), bt.takeConnectToggle());
    try testing.expect(bt.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!bt.show_rssi);
    try testing.expect(bt.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!bt.show_battery);
    try testing.expect(bt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bt, "");
    try expectRender(testing.allocator, 1, 1, BluetoothDevices{}, "N");
}
