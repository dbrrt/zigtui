//! `ExplainPlan`: the steps of a database query, with where the time went and
//! where the estimate of the rows was far off.

const std = @import("std");
const bars = @import("../bars.zig");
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

pub const PlanNode = struct {
    name: []const u8,
    /// The table or index, or the condition.
    target: []const u8 = "",
    depth: u16 = 0,
    /// Time in this step alone.
    ms: f64 = 0,
    rows: f64 = 0,
    estimate: ?f64 = null,

    /// How many times too low or too high the estimate was, 1 when it is right.
    pub fn missedBy(self: PlanNode) f64 {
        const guess = @max(self.estimate orelse return 1, 1);
        const real = @max(self.rows, 1);
        return if (real > guess) real / guess else guess / real;
    }
};

pub const ExplainPlan = struct {
    nodes: []const PlanNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The estimate is marked when it is wrong by this factor.
    warn_factor: f64 = 10,
    focused: bool = true,
    style: Style = .{},
    target_style: Style = Style.default.withFg(.cyan),
    slow_style: Style = Style.default.withFg(.red),
    bar_style: Style = Style.default.withFg(.blue),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *ExplainPlan, key: Key, area: Rect) bool {
        return self.focused and rows.handleKey(self, key, self.nodes.len, area.height);
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *ExplainPlan, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.nodes.len) != .none;
    }

    pub fn render(self: ExplainPlan, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.nodes.len == 0) return;
        buf.fill(area, " ", self.style);
        var total: f64 = 0;
        for (self.nodes) |node| total += @max(node.ms, 0);
        const lane: u16 = if (area.width >= 48) 10 else 0;
        var it = rows.visible(self, self.nodes.len, area);
        while (it.next()) |row| {
            const node = self.nodes[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.nodes.len - 1), buf);
            const share = if (total > 0) node.ms / total else 0;
            const st = (if (share >= 0.5) self.slow_style else self.bar_style).over(base);
            var a: [32]u8 = undefined;
            const wide = @min(area.width * 2 / 3, 23 + lane);
            var rest = rows.first(row.rect, row.rect.width - wide);
            var right = rows.skip(row.rect, row.rect.width - wide);
            rest = rows.skip(rest, @as(usize, node.depth -| 1) * 2);
            if (node.depth > 0) rest = rows.left(rest, "╰ ", self.meta_style.over(base), buf);
            rest = rows.skip(rows.left(rest, node.name, base, buf), 1);
            rows.cut(rest, node.target, self.target_style.over(base), buf);
            if (lane > 0) {
                const spot = rows.first(rows.skip(right, 1), lane);
                bars.draw(buf, spot, .right, 0, eighths(share, lane), st);
                right = rows.skip(right, lane + 1);
            }
            right = rows.number(right, format.duration(if (node.ms > 0) @intFromFloat(@min(node.ms, 1e15)) else 0, &a), 7, if (share >= 0.5) st else base, buf);
            right = rows.number(right, format.compact(node.rows, &a), 5, base, buf);
            const off = node.missedBy();
            if (off >= self.warn_factor) _ = rows.leftFmt(right, "! {s}×", .{format.compact(off, &a)}, self.warning_style.over(base), buf);
        }
    }

    fn eighths(share: f64, lane: u16) u32 {
        const cells = @as(f64, @floatFromInt(lane)) * 8;
        return if (share > 0) @intFromFloat(@min(@ceil(share * cells), cells)) else 0;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "time, rows and a wrong estimate" {
    const plan: ExplainPlan = .{ .focused = false, .nodes = &.{
        .{ .name = "Sort", .target = "by age", .ms = 10, .rows = 900, .estimate = 1000 },
        .{ .name = "Scan", .target = "orders", .depth = 1, .ms = 30, .rows = 9000, .estimate = 9 },
    } };
    try testing.expectEqual(1000, plan.nodes[1].missedBy());
    try expectRender(testing.allocator, 48, 2, plan,
        \\Sort by age      ██▌          10ms   900
        \\╰ Scan orders    ███████▌     30ms    9k ! 1k×
    );
}
