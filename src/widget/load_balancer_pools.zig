//! `LoadBalancerPools`: L4/L7 pool members table displaying balancing algorithm
//! (`ewma`/`least_conn`), active connections, traffic weight, and drain state.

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

pub const LbMemberState = enum {
    healthy_up,
    draining,
    probe_failing,
};

pub const LbPoolMemberRow = struct {
    backend_endpoint: []const u8,
    algo_tag: []const u8 = "ewma",
    active_conns: u16 = 0,
    weight: u8 = 100,
    state: LbMemberState = .healthy_up,
};

pub const LoadBalancerPools = struct {
    pool_title: []const u8 = "L7 Pool: api-orders (ewma)",
    members: []const LbPoolMemberRow = &.{},
    selected: usize = 0,
    drain_requested: ?usize = null,
    show_weights: bool = true,
    show_algo: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No load-balancer pool members",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    draining_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    failing_danger_style: Style = Style.default.withFg(.red).withBold(),
    conn_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: LbMemberState) []const u8 {
        return switch (st) {
            .healthy_up => "✓UP   ",
            .draining => "~DRAIN",
            .probe_failing => "✕DOWN ",
        };
    }

    pub fn healthyMemberCount(self: LoadBalancerPools) usize {
        var count: usize = 0;
        for (self.members) |mb| {
            if (mb.state == .healthy_up) count += 1;
        }
        return count;
    }

    pub fn takeDrain(self: *LoadBalancerPools) ?usize {
        const req = self.drain_requested;
        self.drain_requested = null;
        return req;
    }

    pub fn handleKey(self: *LoadBalancerPools, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('w', .{})) {
            self.show_weights = !self.show_weights;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_algo = !self.show_algo;
            return true;
        }
        const n = self.members.len;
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
        if (key.is(.enter) or key.matches('d', .{})) {
            self.drain_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LoadBalancerPools, event: MouseEvent, area: Rect) bool {
        const n = self.members.len;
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
            if (next == cur) self.drain_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LoadBalancerPools, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.members.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const up_st = self.healthy_success_style.over(self.style);
        const drn_st = self.draining_warning_style.over(self.style);
        const dwn_st = self.failing_danger_style.over(self.style);
        const con_st = self.conn_info_style.over(self.style);
        const up_cnt = self.healthyMemberCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} healthy",
                .{ up_cnt, n },
                if (up_cnt == n) up_st else drn_st,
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
            const mb = self.members[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const st_style = switch (mb.state) {
                .healthy_up => up_st,
                .draining => drn_st,
                .probe_failing => dwn_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " c:{d}", .{mb.active_conns}, con_st, buf);
            if (self.show_weights) {
                rem = rows.rightFmt(rem, 6, " w:{d}", .{mb.weight}, meta, buf);
            }
            if (self.show_algo and mb.algo_tag.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{mb.algo_tag}, meta, buf);
            }

            rem = rows.left(rem, stateBadge(mb.state), st_style, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                mb.backend_endpoint,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "load balancer pools counts healthy backends and toggles weights and algo" {
    var lbp: LoadBalancerPools = .{
        .members = &.{
            .{ .backend_endpoint = "10.44.4.11:8080", .algo_tag = "ewma", .active_conns = 84, .weight = 100, .state = .healthy_up },
            .{ .backend_endpoint = "10.44.4.12:8080", .algo_tag = "ewma", .active_conns = 12, .weight = 50, .state = .draining },
        },
    };
    try testing.expectEqual(@as(usize, 1), lbp.healthyMemberCount());
    try testing.expect(lbp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lbp.selected);
    try testing.expect(lbp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), lbp.takeDrain());
    try testing.expect(lbp.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!lbp.show_weights);
    try testing.expect(lbp.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!lbp.show_algo);
    try testing.expect(lbp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), lbp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lbp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lbp, "");
    try expectRender(testing.allocator, 1, 1, LoadBalancerPools{}, "N");
}
