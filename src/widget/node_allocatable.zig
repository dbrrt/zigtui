//! `NodeAllocatable`: cluster node capacity bars comparing allocatable,
//! requested, actual used millicores, and cordoned/taint scheduling status.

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

pub const ClusterNodeSchedule = enum {
    schedulable,
    cordoned,
    tainted,
    draining,
};

pub const NodeCapacityRow = struct {
    node_name: []const u8,
    allocatable_mcpu: u32 = 4000,
    requested_mcpu: u32 = 0,
    used_mcpu: u32 = 0,
    taint_tag: []const u8 = "",
    schedule: ClusterNodeSchedule = .schedulable,
};

pub const NodeAllocatable = struct {
    cluster_title: []const u8 = "Cluster Node Capacity",
    nodes: []const NodeCapacityRow = &.{},
    selected: usize = 0,
    cordon_toggle_requested: ?usize = null,
    show_taints: bool = true,
    show_requested: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cluster nodes registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    used_success_style: Style = Style.default.withFg(.green).withBold(),
    req_info_style: Style = Style.default.withFg(.cyan),
    cordon_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drain_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn schedulableCount(self: NodeAllocatable) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.schedule == .schedulable) count += 1;
        }
        return count;
    }

    pub fn clusterUsedPct(self: NodeAllocatable) u8 {
        var alloc_sum: u64 = 0;
        var used_sum: u64 = 0;
        for (self.nodes) |nd| {
            alloc_sum +|= nd.allocatable_mcpu;
            used_sum +|= @min(nd.used_mcpu, nd.allocatable_mcpu);
        }
        if (alloc_sum == 0) return 0;
        return @intCast(@min((used_sum * 100) / alloc_sum, 100));
    }

    pub fn takeCordonToggle(self: *NodeAllocatable) ?usize {
        const c = self.cordon_toggle_requested;
        self.cordon_toggle_requested = null;
        return c;
    }

    pub fn handleKey(self: *NodeAllocatable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_taints = !self.show_taints;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_requested = !self.show_requested;
            return true;
        }
        const n = self.nodes.len;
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
            self.cordon_toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *NodeAllocatable, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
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
            if (next == cur) self.cordon_toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: NodeAllocatable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const usd_st = self.used_success_style.over(self.style);
        const req_st = self.req_info_style.over(self.style);
        const crd_st = self.cordon_warning_style.over(self.style);
        const drn_st = self.drain_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} rdy · {d}% used",
                .{ self.schedulableCount(), n, self.clusterUsedPct() },
                req_st,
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
            const nd = self.nodes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const sch_st = switch (nd.schedule) {
                .schedulable => usd_st,
                .cordoned, .tainted => crd_st,
                .draining => drn_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_taints) {
                if (nd.taint_tag.len > 0) {
                    rem = rows.rightFmt(rem, 6, " [~{s}]", .{nd.taint_tag}, crd_st, buf);
                } else {
                    const badge = switch (nd.schedule) {
                        .schedulable => " [✓RDY] ",
                        .cordoned => " [!CRDN]",
                        .tainted => " [~TNT] ",
                        .draining => " [✕DRN] ",
                    };
                    rem = rows.right(rem, badge, 6, sch_st, buf);
                }
            }

            const alloc: u64 = @max(nd.allocatable_mcpu, 1);
            const used_pct: u32 = @intCast(@min((@as(u64, nd.used_mcpu) * 100) / alloc, 999));
            const req_pct: u32 = @intCast(@min((@as(u64, nd.requested_mcpu) * 100) / alloc, 999));
            if (self.show_requested) {
                rem = rows.rightFmt(rem, 6, " {d:>2}%/{d:>2}%", .{ used_pct, req_pct }, req_st, buf);
            } else {
                rem = rows.rightFmt(rem, 6, " {d:>3}%", .{used_pct}, usd_st, buf);
            }

            var nbuf: [20]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<10} ", .{nd.node_name}) catch nd.node_name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width < 4) continue;
            const used_cells: u16 = @intCast(@min((@as(u64, nd.used_mcpu) * rem.width) / alloc, rem.width));
            const req_cells: u16 = @intCast(@min((@as(u64, nd.requested_mcpu) * rem.width) / alloc, rem.width));
            var cx: u16 = 0;
            while (cx < rem.width) : (cx += 1) {
                if (cx < used_cells) {
                    _ = buf.setCell(rem.x + cx, y, "█", sch_st);
                } else if (self.show_requested and cx < req_cells) {
                    _ = buf.setCell(rem.x + cx, y, "▒", req_st);
                } else {
                    _ = buf.setCell(rem.x + cx, y, "░", trk_st);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "node allocatable computes cluster usage and toggles cordon and requested overlay" {
    var na: NodeAllocatable = .{
        .cluster_title = "Nodes: bistro-prod",
        .nodes = &.{
            .{ .node_name = "oven-01", .allocatable_mcpu = 8000, .requested_mcpu = 6400, .used_mcpu = 4000, .schedule = .schedulable },
            .{ .node_name = "grill-02", .allocatable_mcpu = 8000, .requested_mcpu = 7200, .used_mcpu = 2400, .taint_tag = "gpu", .schedule = .cordoned },
        },
    };
    try testing.expectEqual(@as(usize, 1), na.schedulableCount());
    try testing.expectEqual(@as(u8, 40), na.clusterUsedPct());
    try testing.expect(na.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), na.selected);
    try testing.expect(na.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expectEqual(@as(?usize, 1), na.takeCordonToggle());
    try testing.expect(na.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!na.show_taints);
    try testing.expect(na.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!na.show_requested);
    try testing.expect(na.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), na.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    na.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, na, "");
    try expectRender(testing.allocator, 1, 1, NodeAllocatable{}, "N");
}
