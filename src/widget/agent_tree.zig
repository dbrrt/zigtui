//! `AgentTree`: a live tree of parent and delegated sub-agents with their
//! tasks, states and token totals.

const Spinner = @import("spinner.zig").Spinner;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const AgentNode = struct {
    name: []const u8,
    task: []const u8 = "",
    /// Nesting level under the root agent (`0` for root).
    level: u8 = 0,
    status: Status = .running,
    tokens: ?u64 = null,
    elapsed_ms: ?u64 = null,

    pub const Status = enum {
        pending,
        running,
        done,
        failed,
    };
};

pub const AgentTree = struct {
    nodes: []const AgentNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    /// Advanced by `tick`.
    counter: usize = 0,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    guide_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),

    pub fn tick(self: *AgentTree) void {
        self.counter +%= 1;
    }

    fn current(self: *const AgentTree) usize {
        return @min(self.selected, self.nodes.len -| 1);
    }

    fn view(self: *const AgentTree, height: u16) Viewport {
        return .{ .total = self.nodes.len, .height = height, .offset = @min(self.offset, self.nodes.len -| height) };
    }

    /// Arrow, paging, Home and End keys move the selection. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *AgentTree, key: Key, area: Rect) bool {
        if (!self.focused or self.nodes.len == 0) return false;
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v = self.view(area.height);
        self.selected = v.moved(self.current(), move);
        self.offset = v.reveal(self.selected);
        return true;
    }

    /// A left press selects a node, and the wheel scrolls. Returns whether
    /// the event was consumed.
    pub fn handleMouse(self: *AgentTree, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or self.nodes.len == 0) return false;
        const v = self.view(area.height);
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = v.rowAt(area, event.position()) orelse return false;
        self.selected = row;
        return true;
    }

    fn hasSiblingBelow(nodes: []const AgentNode, index: usize, level: u8) bool {
        for (nodes[index + 1 ..]) |later| {
            if (later.level < level) return false;
            if (later.level == level) return true;
        }
        return false;
    }

    pub fn render(self: AgentTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.nodes.len == 0) return;

        const sel = self.current();
        const v = self.view(area.height);
        const offset = v.offset;

        for (0..area.height) |k| {
            const idx = offset + k;
            if (idx >= self.nodes.len) break;
            const row: Rect = .init(area.x, area.y + @as(u16, @intCast(k)), area.width, 1);
            self.renderRow(idx, idx == sel, row, buf);
        }
    }

    fn renderRow(self: *const AgentTree, index: usize, is_selected: bool, row: Rect, buf: *Buffer) void {
        const node = self.nodes[index];
        const base = if (is_selected and self.focused) self.selected_style.over(self.style) else self.style;
        buf.fill(row, " ", base);

        var x = row.x;
        const guide_st = self.guide_style.over(base);
        const capped_level: u8 = @min(node.level, 8);
        if (capped_level > 0) {
            var d: u8 = 1;
            while (d < capped_level and x < row.right()) : (d += 1) {
                const bar = if (hasSiblingBelow(self.nodes, index, d)) "│ " else "  ";
                x = buf.setString(x, row.y, bar, row.right() - x, guide_st);
            }
            if (x < row.right()) {
                const branch = if (hasSiblingBelow(self.nodes, index, capped_level)) "├─" else "└─";
                x = buf.setString(x, row.y, branch, row.right() - x, guide_st);
            }
        }

        if (x < row.right()) {
            x = switch (node.status) {
                .pending => buf.setString(x, row.y, "○", row.right() - x, self.meta_style.over(base)),
                .running, .done, .failed => blk: {
                    const spinner: Spinner = .{
                        .counter = self.counter,
                        .style = base,
                        .success_style = self.success_style.over(base),
                        .error_style = self.error_style.over(base),
                        .state = switch (node.status) {
                            .done => .success,
                            .failed => .failure,
                            else => .running,
                        },
                    };
                    spinner.render(.init(x, row.y, row.right() - x, 1), buf);
                    break :blk x + @min(row.right() - x, spinner.width());
                },
            };
        }

        var right = row.right();
        var dur_buf: [32]u8 = undefined;
        const dur = if (node.elapsed_ms) |ms| format.duration(ms, &dur_buf) else "";
        var tok_buf: [32]u8 = undefined;
        const tok = if (node.tokens) |t| format.compact(@floatFromInt(t), &tok_buf) else "";
        const name_w = text.width(node.name);
        const min_left = x +| 1 +| @min(name_w, 4);

        for ([_][]const u8{ dur, tok }) |badge| {
            const bw = text.width(badge);
            if (bw == 0 or min_left +| bw +| 1 > right) continue;
            right -= bw;
            _ = buf.setString(right, row.y, badge, bw, self.meta_style.over(base));
            right -= 1;
        }

        x = @min(x + 1, right);
        if (right > x) {
            (Content{ .text = node.name }).draw(.init(x, row.y, right - x, 1), buf, self.title_style.over(base), .left, "…");
        }
        x = @min(x +| name_w +| 1, right);
        if (node.task.len > 0 and right - x >= @min(text.width(node.task), 4)) {
            (Content{ .text = node.task }).draw(.init(x, row.y, right - x, 1), buf, self.meta_style.over(base), .left, "…");
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "agent tree renders branches and navigates" {
    var tree: AgentTree = .{
        .nodes = &.{
            .{ .name = "Lead", .task = "plan fix", .status = .running, .tokens = 3200 },
            .{ .name = "Search", .task = "orders.zig", .level = 1, .status = .done, .elapsed_ms = 800 },
            .{ .name = "Verify", .task = "zig test", .level = 1, .status = .pending },
        },
        .focused = true,
    };
    const area: Rect = .init(0, 0, 30, 3);
    try expectRender(testing.allocator, 30, 3, tree,
        \\⠋ Lead plan fix           3.2k
        \\├─✓ Search orders.zig    800ms
        \\└─○ Verify zig test
    );
    try testing.expect(tree.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(1, tree.selected);
    try testing.expect(tree.handleMouse(.{ .col = 4, .row = 2, .button = .left, .action = .press }, area));
    try testing.expectEqual(2, tree.selected);
}

test "every size" {
    const tree: AgentTree = .{
        .nodes = &.{
            .{ .name = "Root", .level = 0, .status = .done },
            .{ .name = "Sub", .level = 2, .status = .failed, .tokens = 900, .elapsed_ms = 1000 },
        },
        .focused = true,
    };
    for (0..18) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        tree.render(buf.area, &buf);
    };
}

test "the wheel scrolls away from the selection" {
    var tree: AgentTree = .{ .nodes = &.{ .{ .name = "one", .status = .pending }, .{ .name = "two", .status = .pending }, .{ .name = "six", .status = .pending } }, .focused = true };
    const area: Rect = .init(0, 0, 8, 2);
    try testing.expect(tree.handleMouse(.{ .col = 0, .row = 0, .button = .none, .action = .scroll_down }, area));
    try expectRender(testing.allocator, 8, 2, tree, "○ two\n○ six");
    try testing.expect(tree.handleMouse(.{ .col = 0, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(1, tree.selected);
}
