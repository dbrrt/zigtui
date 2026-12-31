//! `ArpNeighborTable`: IPv4 ARP and IPv6 NDP neighbor cache showing IP
//! address, MAC + vendor OUI tag, network interface, and NUD reachability state.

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

pub const NeighborNudState = enum {
    reachable,
    stale,
    delay_probe,
    incomplete_failed,
};

pub const ArpNeighborRow = struct {
    ip_addr: []const u8,
    mac_vendor: []const u8,
    iface: []const u8 = "eth0",
    nud_state: NeighborNudState = .reachable,
};

pub const ArpNeighborTable = struct {
    title: []const u8 = "ARP / IPv6 NDP Neighbors",
    neighbors: []const ArpNeighborRow = &.{},
    selected: usize = 0,
    flush_requested: ?usize = null,
    show_iface: bool = true,
    show_mac: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ARP or NDP neighbors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    reachable_success_style: Style = Style.default.withFg(.green),
    stale_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    mac_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn nudBadge(st: NeighborNudState) []const u8 {
        return switch (st) {
            .reachable => "✓REACH",
            .stale => "~STALE",
            .delay_probe => "~PROBE",
            .incomplete_failed => "✕FAIL ",
        };
    }

    pub fn reachableCount(self: ArpNeighborTable) usize {
        var count: usize = 0;
        for (self.neighbors) |nb| {
            if (nb.nud_state == .reachable) count += 1;
        }
        return count;
    }

    pub fn takeFlush(self: *ArpNeighborTable) ?usize {
        const req = self.flush_requested;
        self.flush_requested = null;
        return req;
    }

    pub fn handleKey(self: *ArpNeighborTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_iface = !self.show_iface;
            return true;
        }
        if (key.matches('m', .{})) {
            self.show_mac = !self.show_mac;
            return true;
        }
        const n = self.neighbors.len;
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
            self.flush_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ArpNeighborTable, event: MouseEvent, area: Rect) bool {
        const n = self.neighbors.len;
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
            if (next == cur) self.flush_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ArpNeighborTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.neighbors.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rch_st = self.reachable_success_style.over(self.style);
        const stl_st = self.stale_warning_style.over(self.style);
        const fld_st = self.failed_danger_style.over(self.style);
        const mac_st = self.mac_info_style.over(self.style);
        const reach = self.reachableCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} reach",
                .{ reach, n },
                if (reach == n) rch_st else stl_st,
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
            const nb = self.neighbors[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const st_style = switch (nb.nud_state) {
                .reachable => rch_st,
                .stale, .delay_probe => stl_st,
                .incomplete_failed => fld_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_iface) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{nb.iface}, meta, buf);
            }
            if (self.show_mac) {
                rem = rows.rightFmt(rem, 8, " {s}", .{nb.mac_vendor}, mac_st, buf);
            }

            rem = rows.left(rem, nudBadge(nb.nud_state), st_style, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                nb.ip_addr,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "arp neighbor table counts reachable neighbors and toggles iface and mac" {
    var arp: ArpNeighborTable = .{
        .neighbors = &.{
            .{ .ip_addr = "10.44.1.10", .mac_vendor = "dc:a6:32(RPi)", .iface = "eth0", .nud_state = .reachable },
            .{ .ip_addr = "10.44.1.45", .mac_vendor = "00:1b:44(Epson)", .iface = "vlan20", .nud_state = .stale },
        },
    };
    try testing.expectEqual(@as(usize, 1), arp.reachableCount());
    try testing.expect(arp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), arp.selected);
    try testing.expect(arp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), arp.takeFlush());
    try testing.expect(arp.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!arp.show_iface);
    try testing.expect(arp.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!arp.show_mac);
    try testing.expect(arp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), arp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    arp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, arp, "");
    try expectRender(testing.allocator, 1, 1, ArpNeighborTable{}, "N");
}
