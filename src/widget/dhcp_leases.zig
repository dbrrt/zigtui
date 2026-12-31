//! `DhcpLeases`: active DHCP pool leases table displaying client IP, hostname,
//! MAC suffix, remaining lease progress bar, and static-reservation pin flag.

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

pub const DhcpLeaseEntry = struct {
    ip_addr: []const u8,
    hostname: []const u8,
    mac_short: []const u8,
    remaining_pct: u8 = 75,
    remaining_label: []const u8 = "18h",
    static_pinned: bool = false,
};

pub const DhcpLeases = struct {
    pool_title: []const u8 = "DHCP Pool: vlan20-pos",
    expiring_warn_pct: u8 = 15,
    leases: []const DhcpLeaseEntry = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_mac: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active DHCP pool leases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    expiring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pinned_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    ip_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pinnedLeaseCount(self: DhcpLeases) usize {
        var count: usize = 0;
        for (self.leases) |ls| {
            if (ls.static_pinned) count += 1;
        }
        return count;
    }

    pub fn takePin(self: *DhcpLeases) ?usize {
        const req = self.pin_requested;
        self.pin_requested = null;
        return req;
    }

    pub fn handleKey(self: *DhcpLeases, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_mac = !self.show_mac;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.leases.len;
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
            self.pin_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DhcpLeases, event: MouseEvent, area: Rect) bool {
        const n = self.leases.len;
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
            if (next == cur) self.pin_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DhcpLeases, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.leases.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const exp_st = self.expiring_warning_style.over(self.style);
        const pin_st = self.pinned_accent_style.over(self.style);
        const ip_st = self.ip_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const pinned = self.pinnedLeaseCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} leases | {d} pin",
                .{ n, pinned },
                act_st,
                buf,
            );
            rows.cut(hdr, self.pool_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ls = self.leases[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct: u8 = std.math.clamp(ls.remaining_pct, 0, 100);
            const bar_st = if (ls.static_pinned)
                pin_st
            else if (pct <= self.expiring_warn_pct)
                exp_st
            else
                act_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (ls.static_pinned) {
                rem = rows.right(rem, " [PIN]", 6, pin_st, buf);
            } else {
                rem = rows.rightFmt(rem, 6, " {s}", .{ls.remaining_label}, bar_st, buf);
            }

            if (self.show_bars and rem.width > 18) {
                const bw: u16 = 5;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const filled: u16 = if (ls.static_pinned) bw else @intCast((@as(usize, pct) * bw + 50) / 100);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) bar_st else trk_st,
                    );
                }
            }

            if (self.show_mac and ls.mac_short.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s} ", .{ls.mac_short}, meta, buf);
            }

            var ibuf: [24]u8 = undefined;
            const itxt = std.fmt.bufPrint(&ibuf, "{s} ", .{ls.ip_addr}) catch "";
            rem = rows.left(rem, itxt, ip_st, buf);

            rows.cut(
                rem,
                ls.hostname,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dhcp leases counts pinned reservations and toggles mac and bars" {
    var dl: DhcpLeases = .{
        .leases = &.{
            .{ .ip_addr = "10.44.20.11", .hostname = "kds-expo-01", .mac_short = "..a4:18", .remaining_pct = 100, .static_pinned = true },
            .{ .ip_addr = "10.44.20.64", .hostname = "sommelier-pad", .mac_short = "..c9:02", .remaining_pct = 10, .remaining_label = "14m" },
        },
    };
    try testing.expectEqual(@as(usize, 1), dl.pinnedLeaseCount());
    try testing.expect(dl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dl.selected);
    try testing.expect(dl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dl.takePin());
    try testing.expect(dl.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!dl.show_mac);
    try testing.expect(dl.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!dl.show_bars);
    try testing.expect(dl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dl, "");
    try expectRender(testing.allocator, 1, 1, DhcpLeases{}, "N");
}
