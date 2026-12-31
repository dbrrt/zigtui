//! `RoutingTable`: kernel and VRF RIB/FIB routing table (`destination`,
//! `gateway`, `iface`, `metric`, `proto`) with longest-prefix-match (LPM) highlight.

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

pub const RouteOriginProto = enum {
    connected,
    static_route,
    bgp,
    ospf,
    wireguard,
};

pub const FibRouteRow = struct {
    prefix_cidr: []const u8,
    gateway: []const u8 = "direct",
    iface: []const u8 = "eth0",
    metric: u16 = 100,
    proto: RouteOriginProto = .static_route,
    lpm_matched: bool = false,
};

pub const RoutingTable = struct {
    vrf_title: []const u8 = "RIB/FIB: vrf-bistro",
    routes: []const FibRouteRow = &.{},
    selected: usize = 0,
    probe_requested: ?usize = null,
    show_metrics: bool = true,
    show_proto: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No routes in FIB table",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lpm_success_style: Style = Style.default.withFg(.green).withBold(),
    gateway_info_style: Style = Style.default.withFg(.cyan),
    proto_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn protoTag(p: RouteOriginProto) []const u8 {
        return switch (p) {
            .connected => "CONN",
            .static_route => "STAT",
            .bgp => "BGP ",
            .ospf => "OSPF",
            .wireguard => "WG  ",
        };
    }

    pub fn matchedRouteCount(self: RoutingTable) usize {
        var count: usize = 0;
        for (self.routes) |rt| {
            if (rt.lpm_matched) count += 1;
        }
        return count;
    }

    pub fn takeProbe(self: *RoutingTable) ?usize {
        const req = self.probe_requested;
        self.probe_requested = null;
        return req;
    }

    pub fn handleKey(self: *RoutingTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_metrics = !self.show_metrics;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_proto = !self.show_proto;
            return true;
        }
        const n = self.routes.len;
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
            self.probe_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RoutingTable, event: MouseEvent, area: Rect) bool {
        const n = self.routes.len;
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
            if (next == cur) self.probe_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RoutingTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.routes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const lpm_st = self.lpm_success_style.over(self.style);
        const gw_st = self.gateway_info_style.over(self.style);
        const pr_st = self.proto_accent_style.over(self.style);
        const hits = self.matchedRouteCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} routes | {d} LPM",
                .{ n, hits },
                if (hits > 0) lpm_st else gw_st,
                buf,
            );
            rows.cut(hdr, self.vrf_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rt = self.routes[idx];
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
            if (self.show_metrics) {
                rem = rows.rightFmt(rem, 6, " [{d}]", .{rt.metric}, meta, buf);
            }
            rem = rows.rightFmt(rem, 8, " via {s}@{s}", .{ rt.gateway, rt.iface }, gw_st, buf);

            if (rt.lpm_matched) {
                rem = rows.left(rem, "★ ", lpm_st, buf);
            }
            if (self.show_proto) {
                rem = rows.left(rem, protoTag(rt.proto), pr_st, buf);
                rem = rows.left(rem, " ", self.style, buf);
            }

            rows.cut(
                rem,
                rt.prefix_cidr,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (rt.lpm_matched)
                    lpm_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "routing table counts LPM hits and toggles metrics and protocol tags" {
    var rt: RoutingTable = .{
        .routes = &.{
            .{ .prefix_cidr = "10.44.8.0/24", .gateway = "10.44.0.2", .iface = "wg0", .metric = 20, .proto = .wireguard, .lpm_matched = true },
            .{ .prefix_cidr = "0.0.0.0/0", .gateway = "192.0.2.1", .iface = "eth0", .metric = 100, .proto = .bgp },
        },
    };
    try testing.expectEqual(@as(usize, 1), rt.matchedRouteCount());
    try testing.expect(rt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rt.selected);
    try testing.expect(rt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rt.takeProbe());
    try testing.expect(rt.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!rt.show_metrics);
    try testing.expect(rt.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!rt.show_proto);
    try testing.expect(rt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rt, "");
    try expectRender(testing.allocator, 1, 1, RoutingTable{}, "N");
}
