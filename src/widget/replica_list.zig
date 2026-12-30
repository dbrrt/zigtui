//! `ReplicaList`: database primary and read replicas with replication role,
//! WAL lag, and keys to inspect, pause replay, or promote a standby.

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

pub const ReplicaNode = struct {
    name: []const u8,
    role: enum { primary, sync, async } = .async,
    state: enum { streaming, lagging, paused, offline } = .streaming,
    region: []const u8 = "",
    lag_ms: u64 = 0,
    lag_bytes: u64 = 0,
};

pub const ReplicaList = struct {
    replicas: []const ReplicaNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    primary_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, promote: usize, toggle_replay: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ReplicaList) ?Request {
        return rows.take(&self.request);
    }

    /// Worst replication delay in milliseconds across standby nodes.
    pub fn maxLagMs(self: ReplicaList) u64 {
        var worst: u64 = 0;
        for (self.replicas) |rep| {
            if (rep.role != .primary) worst = @max(worst, rep.lag_ms);
        }
        return worst;
    }

    /// Enter inspects a node, `p` promotes a standby, and Space pauses or
    /// resumes WAL replay.
    pub fn handleKey(self: *ReplicaList, key: Key, area: Rect) bool {
        const n = self.replicas.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('p', .{})) {
            if (self.replicas[at].role == .primary) return false;
            self.request = .{ .promote = at };
        } else if (key.matches(' ', .{})) {
            if (self.replicas[at].role == .primary) return false;
            self.request = .{ .toggle_replay = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *ReplicaList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.replicas.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: ReplicaList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.replicas.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.replicas, "name", area.width / 3);
        var it = rows.visible(self, self.replicas.len, area);
        while (it.next()) |row| {
            const rep = self.replicas[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.replicas.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const mark_st = if (rep.role == .primary)
                .{ "★ ", self.primary_style.over(base) }
            else switch (rep.state) {
                .streaming => .{ "● ", self.ok_style.over(base) },
                .lagging => .{ "! ", self.warning_style.over(base) },
                .paused => .{ "‖ ", self.warning_style.over(base) },
                .offline => .{ "✗ ", self.danger_style.over(base) },
            };
            const role_str = switch (rep.role) {
                .primary => "primary",
                .sync => "sync",
                .async => "async",
            };
            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.column(rest, rep.name, names, if (rep.role == .primary) self.primary_style.over(base) else base, buf);
            rest = rows.column(rest, role_str, 7, meta, buf);
            if (rep.role != .primary) {
                if (rep.state == .offline) {
                    rest = rows.right(rest, "offline", 6, self.danger_style.over(base), buf);
                } else {
                    var lag_buf: [32]u8 = undefined;
                    const lag_st = if (rep.state == .lagging) self.warning_style.over(base) else meta;
                    rest = rows.right(rest, format.duration(rep.lag_ms, &lag_buf), 6, lag_st, buf);
                    if (rep.lag_bytes > 0) {
                        var sz_buf: [32]u8 = undefined;
                        rest = rows.right(rest, format.size(rep.lag_bytes, &sz_buf), 8, lag_st, buf);
                    }
                }
            }
            rows.cut(rest, rep.region, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "database replicas, lag formatting and promotion" {
    var list: ReplicaList = .{ .replicas = &.{
        .{ .name = "orders-0", .role = .primary, .region = "tokyo-a" },
        .{ .name = "orders-1", .role = .sync, .region = "tokyo-b", .lag_ms = 4 },
        .{ .name = "orders-2", .role = .async, .state = .lagging, .region = "osaka-a", .lag_ms = 3_000, .lag_bytes = 2_097_152 },
    } };
    try testing.expectEqual(@as(u64, 3_000), list.maxLagMs());
    try expectRender(testing.allocator, 48, 3, list,
        \\★ orders-0 primary tokyo-a
        \\● orders-1 sync    tokyo-b                   4ms
        \\! orders-2 async   osaka-a            2.0 MiB 3s
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(!list.handleKey(.{ .code = .{ .char = 'p' } }, area));
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'p' } }, area));
    try testing.expectEqual(ReplicaList.Request{ .promote = 1 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, list, "★");
}
