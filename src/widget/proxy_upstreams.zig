//! `ProxyUpstreams`: load-balancer backend targets with health state, routing
//! weight, active in-flight requests, p95 latency, and `d` to drain.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const UpstreamTarget = struct {
    address: []const u8,
    state: enum { healthy, degraded, draining, down } = .healthy,
    weight: u16 = 1,
    active_reqs: u32 = 0,
    p95_ms: u64 = 0,
};

pub const ProxyUpstreams = struct {
    upstreams: []const UpstreamTarget = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No upstreams",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, toggle_drain: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ProxyUpstreams) ?Request {
        return rows.take(&self.request);
    }

    /// Number of targets currently healthy.
    pub fn healthyCount(self: ProxyUpstreams) usize {
        var n: usize = 0;
        for (self.upstreams) |u| {
            if (u.state == .healthy) n += 1;
        }
        return n;
    }

    /// Enter inspects a target, and `d` or Space drains or undrains it.
    pub fn handleKey(self: *ProxyUpstreams, key: Key, area: Rect) bool {
        const n = self.upstreams.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('d', .{}) or key.matches(' ', .{})) {
            self.request = .{ .toggle_drain = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *ProxyUpstreams, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.upstreams.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: ProxyUpstreams, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.upstreams.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const addrs = rows.widest(self.upstreams, "address", area.width / 2);
        var it = rows.visible(self, self.upstreams.len, area);
        while (it.next()) |row| {
            const u = self.upstreams[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.upstreams.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const state_str, const st = switch (u.state) {
                .healthy => .{ "● ", "healthy", self.ok_style.over(base) },
                .degraded => .{ "! ", "degraded", self.warning_style.over(base) },
                .draining => .{ "◐ ", "draining", self.warning_style.over(base) },
                .down => .{ "✗ ", "down", self.danger_style.over(base) },
            };
            var rest = rows.left(row.rect, mark, st, buf);
            rest = rows.column(rest, u.address, addrs, if (u.state == .down) meta else base, buf);
            rest = rows.column(rest, state_str, 8, st, buf);
            if (u.state != .down) {
                var lat_buf: [32]u8 = undefined;
                const lat_st = if (u.state == .degraded) st else meta;
                rest = rows.right(rest, format.duration(u.p95_ms, &lat_buf), 6, lat_st, buf);

                var req_buf: [32]u8 = undefined;
                rest = rows.rightFmt(rest, 6, "{s} req", .{format.compact(@floatFromInt(u.active_reqs), &req_buf)}, base, buf);
            }
            var w_buf: [24]u8 = undefined;
            const w_str = std.fmt.bufPrint(&w_buf, "w={d}", .{u.weight}) catch "";
            rows.cut(rest, w_str, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "proxy upstream health states, active load and draining" {
    var pool: ProxyUpstreams = .{ .upstreams = &.{
        .{ .address = "10.0.1.10:8080", .state = .healthy, .weight = 2, .active_reqs = 42, .p95_ms = 14 },
        .{ .address = "10.0.1.11:8080", .state = .draining, .weight = 1, .active_reqs = 3, .p95_ms = 19 },
        .{ .address = "10.0.1.12:8080", .state = .down, .weight = 1 },
    } };
    try testing.expectEqual(@as(usize, 1), pool.healthyCount());
    try expectRender(testing.allocator, 48, 3, pool,
        \\● 10.0.1.10:8080 healthy  w=2        42 req 14ms
        \\◐ 10.0.1.11:8080 draining w=1         3 req 19ms
        \\✗ 10.0.1.12:8080 down     w=1
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(pool.handleKey(.{ .code = .{ .char = 'd' } }, area));
    try testing.expectEqual(ProxyUpstreams.Request{ .toggle_drain = 0 }, pool.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, pool, "");
    try expectRender(testing.allocator, 1, 1, ProxyUpstreams{}, "N");
}
