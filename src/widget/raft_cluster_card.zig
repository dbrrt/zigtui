//! `RaftClusterCard`: consensus group card showing leader, term, commit index,
//! peer match indexes, lag entries, and election-timeout heartbeat bars.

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

pub const RaftPeerRole = enum {
    leader,
    follower,
    candidate,
    learner,
};

pub const RaftPeerRow = struct {
    node_id: []const u8,
    role: RaftPeerRole = .follower,
    match_index: u64 = 1000,
    heartbeat_ms: u16 = 18,
    healthy: bool = true,
};

pub const RaftClusterCard = struct {
    group_name: []const u8 = "Raft Group: menu-kv-shard-01",
    term: u64 = 42,
    commit_index: u64 = 984_210,
    election_timeout_ms: u16 = 150,
    peers: []const RaftPeerRow = &.{},
    selected: usize = 0,
    stepdown_requested: ?usize = null,
    show_timeout_bars: bool = true,
    show_match_lag: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Raft consensus peers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    leader_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    quorum_success_style: Style = Style.default.withFg(.green),
    lag_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unreachable_danger_style: Style = Style.default.withFg(.red).withBold(),
    term_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthyVoterCount(self: RaftClusterCard) usize {
        var count: usize = 0;
        for (self.peers) |p| {
            if (p.healthy and p.role != .learner) count += 1;
        }
        return count;
    }

    pub fn hasQuorum(self: RaftClusterCard) bool {
        var voters: usize = 0;
        for (self.peers) |p| {
            if (p.role != .learner) voters += 1;
        }
        if (voters == 0) return false;
        return self.healthyVoterCount() >= (voters / 2 + 1);
    }

    pub fn takeStepdown(self: *RaftClusterCard) ?usize {
        const s = self.stepdown_requested;
        self.stepdown_requested = null;
        return s;
    }

    pub fn handleKey(self: *RaftClusterCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_timeout_bars = !self.show_timeout_bars;
            return true;
        }
        if (key.matches('m', .{})) {
            self.show_match_lag = !self.show_match_lag;
            return true;
        }
        const n = self.peers.len;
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
            self.stepdown_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RaftClusterCard, event: MouseEvent, area: Rect) bool {
        const n = self.peers.len;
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
            if (next == cur) self.stepdown_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RaftClusterCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.peers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ldr_st = self.leader_accent_style.over(self.style);
        const ok_st = self.quorum_success_style.over(self.style);
        const lag_st = self.lag_warning_style.over(self.style);
        const err_st = self.unreachable_danger_style.over(self.style);
        const trm_st = self.term_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const quorum = self.hasQuorum();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(
                hdr,
                if (quorum) " [✓QUORUM]" else " [✕LOST]",
                6,
                if (quorum) ok_st else err_st,
                buf,
            );
            hdr = rows.rightFmt(hdr, 6, " T:{d} idx:{d}", .{ self.term, self.commit_index }, trm_st, buf);
            rows.cut(hdr, self.group_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const timeout_cap: u32 = @max(@as(u32, self.election_timeout_ms), 1);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.peers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const lag = self.commit_index -| p.match_index;
            const p_st = if (!p.healthy)
                err_st
            else if (p.role == .leader)
                ldr_st
            else if (lag > 0)
                lag_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}ms", .{p.heartbeat_ms}, p_st, buf);
            if (self.show_timeout_bars and rem.width >= 14) {
                const ratio_pct: usize = @intCast(@min((@as(u64, p.heartbeat_ms) * 100) / timeout_cap, 100));
                const filled: usize = (ratio_pct * 5 + 50) / 100;
                var bbuf: [20]u8 = undefined;
                var pos: usize = 0;
                bbuf[pos] = ' ';
                pos += 1;
                var bi: usize = 0;
                while (bi < 5) : (bi += 1) {
                    const g = if (bi < filled) "█" else "░";
                    @memcpy(bbuf[pos .. pos + g.len], g);
                    pos += g.len;
                }
                rem = rows.right(rem, bbuf[0..pos], 8, if (filled > 0) p_st else trk_st, buf);
            }
            if (self.show_match_lag) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " @{d}(-{d})",
                    .{ p.match_index, lag },
                    if (lag > 0) lag_st else meta,
                    buf,
                );
            }

            const role_tag = switch (p.role) {
                .leader => "[★LDR] ",
                .follower => "[●FLW] ",
                .candidate => "[~CND] ",
                .learner => "[•LRN] ",
            };
            rem = rows.left(rem, if (!p.healthy) "[✕ERR] " else role_tag, p_st, buf);
            rows.cut(
                rem,
                p.node_id,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "raft cluster card computes quorum and toggles timeout bars and lag" {
    var rc: RaftClusterCard = .{
        .commit_index = 5000,
        .peers = &.{
            .{ .node_id = "etcd-eu-1", .role = .leader, .match_index = 5000, .heartbeat_ms = 4 },
            .{ .node_id = "etcd-eu-2", .role = .follower, .match_index = 4998, .heartbeat_ms = 22 },
            .{ .node_id = "etcd-eu-3", .role = .follower, .match_index = 4810, .heartbeat_ms = 148, .healthy = false },
        },
    };
    try testing.expect(rc.hasQuorum());
    try testing.expectEqual(@as(usize, 2), rc.healthyVoterCount());
    try testing.expect(rc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rc.selected);
    try testing.expect(rc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rc.takeStepdown());
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!rc.show_timeout_bars);
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!rc.show_match_lag);
    try testing.expect(rc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, RaftClusterCard{}, "N");
}
