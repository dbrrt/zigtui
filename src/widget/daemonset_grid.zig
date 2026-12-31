//! `DaemonsetGrid`: node-by-DaemonSet rollout matrix highlighting missing,
//! pending, outdated, and healthy system agents across cluster nodes.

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

pub const AgentPodStatus = enum {
    healthy,
    outdated,
    pending,
    missing,
};

pub const DaemonsetAgentRow = struct {
    agent_name: []const u8,
    revision: []const u8 = "v1",
    node_states: []const AgentPodStatus = &.{},
};

pub const DaemonsetGrid = struct {
    cluster_title: []const u8 = "DaemonSet Rollout Matrix",
    agents: []const DaemonsetAgentRow = &.{},
    selected: usize = 0,
    rollout_requested: ?usize = null,
    show_revisions: bool = true,
    show_summary_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No DaemonSets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    outdated_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    missing_danger_style: Style = Style.default.withFg(.red).withBold(),
    pending_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cellGlyph(s: AgentPodStatus) []const u8 {
        return switch (s) {
            .healthy => "[✓]",
            .outdated => "[~]",
            .pending => "[·]",
            .missing => "[✕]",
        };
    }

    pub fn unhealthyCellCount(self: DaemonsetGrid) usize {
        var count: usize = 0;
        for (self.agents) |ag| {
            for (ag.node_states) |st| {
                if (st != .healthy) count += 1;
            }
        }
        return count;
    }

    pub fn takeRollout(self: *DaemonsetGrid) ?usize {
        const r = self.rollout_requested;
        self.rollout_requested = null;
        return r;
    }

    pub fn handleKey(self: *DaemonsetGrid, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('v', .{})) {
            self.show_revisions = !self.show_revisions;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_summary_counts = !self.show_summary_counts;
            return true;
        }
        const n = self.agents.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.rollout_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DaemonsetGrid, event: MouseEvent, area: Rect) bool {
        const n = self.agents.len;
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
            if (next == cur) self.rollout_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DaemonsetGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.agents.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.healthy_success_style.over(self.style);
        const out_st = self.outdated_warning_style.over(self.style);
        const mis_st = self.missing_danger_style.over(self.style);
        const pnd_st = self.pending_info_style.over(self.style);
        const bad = self.unhealthyCellCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} ds · {d} drift",
                .{ n, bad },
                if (bad > 0) out_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.cluster_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ag = self.agents[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var ok_cnt: usize = 0;
            var has_missing = false;
            for (ag.node_states) |st| {
                if (st == .healthy) ok_cnt += 1;
                if (st == .missing) has_missing = true;
            }

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_summary_counts) {
                const c_st = if (has_missing) mis_st else if (ok_cnt < ag.node_states.len) out_st else ok_st;
                rem = rows.rightFmt(rem, 6, " {d}/{d}", .{ ok_cnt, ag.node_states.len }, c_st, buf);
            }
            if (self.show_revisions) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{ag.revision}, meta, buf);
            }

            var abuf: [20]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, "{s:<12} ", .{ag.agent_name}) catch ag.agent_name;
            rem = rows.left(
                rem,
                atxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            for (ag.node_states) |st| {
                if (rem.width < 3) break;
                const cst = switch (st) {
                    .healthy => ok_st,
                    .outdated => out_st,
                    .pending => pnd_st,
                    .missing => mis_st,
                };
                rem = rows.left(rem, cellGlyph(st), cst, buf);
                if (rem.width > 0) rem = rows.left(rem, " ", self.style, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "daemonset grid counts drifted agent cells and triggers rollout" {
    var dg: DaemonsetGrid = .{
        .cluster_title = "DaemonSets: bistro-eu",
        .agents = &.{
            .{ .agent_name = "log-shipper", .revision = "v4", .node_states = &.{ .healthy, .healthy, .outdated, .healthy } },
            .{ .agent_name = "ebpf-probe", .revision = "v2", .node_states = &.{ .healthy, .missing, .pending, .healthy } },
        },
    };
    try testing.expectEqual(@as(usize, 3), dg.unhealthyCellCount());
    try testing.expect(dg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dg.selected);
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), dg.takeRollout());
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!dg.show_revisions);
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!dg.show_summary_counts);
    try testing.expect(dg.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dg, "");
    try expectRender(testing.allocator, 1, 1, DaemonsetGrid{}, "N");
}
