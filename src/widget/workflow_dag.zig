//! `WorkflowDag`: directed multi-agent step graph surfacing completed, active,
//! branched, retried, and pending workflow nodes alongside dependency edges.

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

pub const DagNodeState = enum {
    completed,
    active,
    branched,
    retried,
    pending,
};

pub const DagNode = struct {
    id: []const u8,
    label: []const u8,
    agent: []const u8 = "",
    depends_on: []const u8 = "",
    depth: u8 = 0,
    attempts: u8 = 1,
    latency_ms: u32 = 0,
    state: DagNodeState = .pending,
};

pub const WorkflowDag = struct {
    title: []const u8 = "Workflow DAG",
    nodes: []const DagNode = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No workflow nodes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    branch_info_style: Style = Style.default.withFg(.magenta),
    retry_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pending_muted_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn completedCount(self: WorkflowDag) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.state == .completed) count += 1;
        }
        return count;
    }

    pub fn retryCount(self: WorkflowDag) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.state == .retried or nd.attempts > 1) count += 1;
        }
        return count;
    }

    fn stateGlyph(st: DagNodeState) []const u8 {
        return switch (st) {
            .completed => "✓",
            .active => "▸",
            .branched => "+",
            .retried => "!",
            .pending => "·",
        };
    }

    fn stateStyle(self: WorkflowDag, st: DagNodeState) Style {
        return switch (st) {
            .completed => self.done_success_style.over(self.style),
            .active => self.active_accent_style.over(self.style),
            .branched => self.branch_info_style.over(self.style),
            .retried => self.retry_warning_style.over(self.style),
            .pending => self.pending_muted_style.over(self.style),
        };
    }

    pub fn handleKey(self: *WorkflowDag, key: Key) bool {
        const n = self.nodes.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WorkflowDag, event: MouseEvent, area: Rect) bool {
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: WorkflowDag, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const done_n = self.completedCount();
        const ret_n = self.retryCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const hdr_st = if (ret_n > 0)
                self.retry_warning_style.over(self.style)
            else if (done_n == n)
                self.done_success_style.over(self.style)
            else
                self.active_accent_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d}/{d} done retry:{d}", .{ done_n, n, ret_n }, hdr_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const brd_st = self.border_style.over(self.style);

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

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            const st_style = self.stateStyle(nd.state);

            if (nd.attempts > 1) {
                rem = rows.rightFmt(rem, 4, "x{d} {d}ms", .{ nd.attempts, nd.latency_ms }, st_style, buf);
            } else if (nd.latency_ms > 0) {
                rem = rows.rightFmt(rem, 4, "{d}ms", .{nd.latency_ms}, meta, buf);
            }
            if (nd.depends_on.len > 0) {
                rem = rows.rightFmt(rem, 4, "<-{s} ", .{nd.depends_on}, meta, buf);
            }

            const indent: u8 = @min(nd.depth, 4);
            var d: u8 = 0;
            while (d < indent and rem.width > 4) : (d += 1) {
                rem = rows.left(rem, "│ ", brd_st, buf);
            }
            if (indent > 0 and rem.width > 4) {
                rem = rows.left(rem, "├─", brd_st, buf);
            }

            var bbuf: [24]u8 = undefined;
            const badge = std.fmt.bufPrint(&bbuf, "[{s} {s}] ", .{ stateGlyph(nd.state), nd.id }) catch nd.id;
            rem = rows.left(rem, badge, st_style, buf);

            var lbuf: [56]u8 = undefined;
            const lbl = if (nd.agent.len > 0)
                std.fmt.bufPrint(&lbuf, "{s} (@{s})", .{ nd.label, nd.agent }) catch nd.label
            else
                nd.label;
            rows.cut(
                rem,
                lbl,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "workflow dag tracks completed and retried nodes and navigates graph" {
    var dag: WorkflowDag = .{
        .title = "Menu Planner DAG",
        .nodes = &.{
            .{ .id = "n1", .label = "Parse Dietary Brief", .agent = "intake", .latency_ms = 210, .state = .completed },
            .{ .id = "n2", .label = "Search Seasonal Pantry", .agent = "rag", .depends_on = "n1", .depth = 1, .latency_ms = 340, .state = .branched },
            .{ .id = "n3", .label = "Cost Wine Flight", .agent = "cellar", .depends_on = "n2", .depth = 2, .attempts = 2, .latency_ms = 620, .state = .retried },
            .{ .id = "n4", .label = "Draft Tasting Card", .agent = "chef", .depends_on = "n2,n3", .depth = 2, .state = .active },
        },
    };
    try testing.expectEqual(@as(usize, 1), dag.completedCount());
    try testing.expectEqual(@as(usize, 1), dag.retryCount());
    try testing.expect(dag.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dag.selected);
    try testing.expect(dag.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 52, 6)));
    try testing.expectEqual(@as(usize, 2), dag.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 6));
    defer buf.deinit();
    dag.render(.init(0, 0, 52, 6), &buf);
    try expectRender(testing.allocator, 0, 0, dag, "");
    try expectRender(testing.allocator, 1, 1, WorkflowDag{}, "N");
}
