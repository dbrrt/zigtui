//! `WifiScanner`: `2.4`/`5`/`6 GHz` Wi-Fi SSID and channel occupancy view
//! plotting RSSI `dBm` signal bars, channel width (`20..160MHz`), and WPA security.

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

pub const WifiBandKind = enum {
    band_2g4,
    band_5g,
    band_6g,
};

pub const WifiApScanRow = struct {
    ssid: []const u8,
    band: WifiBandKind = .band_5g,
    channel: u16 = 36,
    width_mhz: u16 = 80,
    rssi_dbm: i16 = -54,
    security_tag: []const u8 = "WPA3",
};

pub const WifiScanner = struct {
    radio_title: []const u8 = "Wi-Fi RF Scan (wlan0)",
    weak_rssi_dbm: i16 = -72,
    networks: []const WifiApScanRow = &.{},
    selected: usize = 0,
    join_requested: ?usize = null,
    show_security: bool = true,
    show_width: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Wi-Fi BSSIDs detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    strong_success_style: Style = Style.default.withFg(.green),
    weak_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    band_info_style: Style = Style.default.withFg(.cyan),
    sec_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn bandTag(b: WifiBandKind) []const u8 {
        return switch (b) {
            .band_2g4 => "2.4G",
            .band_5g => "5G  ",
            .band_6g => "6G  ",
        };
    }

    pub fn strongApCount(self: WifiScanner) usize {
        var count: usize = 0;
        for (self.networks) |ap| {
            if (ap.rssi_dbm > self.weak_rssi_dbm) count += 1;
        }
        return count;
    }

    pub fn takeJoin(self: *WifiScanner) ?usize {
        const req = self.join_requested;
        self.join_requested = null;
        return req;
    }

    pub fn handleKey(self: *WifiScanner, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_security = !self.show_security;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_width = !self.show_width;
            return true;
        }
        const n = self.networks.len;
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
            self.join_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WifiScanner, event: MouseEvent, area: Rect) bool {
        const n = self.networks.len;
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
            if (next == cur) self.join_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WifiScanner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.networks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const str_st = self.strong_success_style.over(self.style);
        const wk_st = self.weak_warning_style.over(self.style);
        const bnd_st = self.band_info_style.over(self.style);
        const sec_st = self.sec_accent_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const strong = self.strongApCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} strong",
                .{ strong, n },
                if (strong > 0) str_st else wk_st,
                buf,
            );
            rows.cut(hdr, self.radio_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ap = self.networks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const rssi_c: i32 = std.math.clamp(@as(i32, ap.rssi_dbm), -95, -30);
            const sig_st = if (ap.rssi_dbm <= self.weak_rssi_dbm) wk_st else str_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}dBm", .{rssi_c}, sig_st, buf);

            if (rem.width > 16) {
                const bw: u16 = 4;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const norm: usize = @intCast(rssi_c + 95);
                const filled: u16 = @intCast((norm * bw + 32) / 65);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) sig_st else trk_st,
                    );
                }
            }

            if (self.show_security and ap.security_tag.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s} ", .{ap.security_tag}, sec_st, buf);
            }
            if (self.show_width) {
                rem = rows.rightFmt(rem, 6, " ch{d}/{d}M", .{ ap.channel, ap.width_mhz }, meta, buf);
            }

            rem = rows.left(rem, bandTag(ap.band), bnd_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                ap.ssid,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "wifi scanner counts strong APs and toggles security and channel width" {
    var wf: WifiScanner = .{
        .networks = &.{
            .{ .ssid = "Bistro-POS-6E", .band = .band_6g, .channel = 37, .width_mhz = 160, .rssi_dbm = -46, .security_tag = "WPA3-E" },
            .{ .ssid = "Patio-Guest", .band = .band_2g4, .channel = 6, .width_mhz = 20, .rssi_dbm = -81, .security_tag = "OWE" },
        },
    };
    try testing.expectEqual(@as(usize, 1), wf.strongApCount());
    try testing.expect(wf.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wf.selected);
    try testing.expect(wf.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wf.takeJoin());
    try testing.expect(wf.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!wf.show_security);
    try testing.expect(wf.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!wf.show_width);
    try testing.expect(wf.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wf.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wf.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wf, "");
    try expectRender(testing.allocator, 1, 1, WifiScanner{}, "N");
}
