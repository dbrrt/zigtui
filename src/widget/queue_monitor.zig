//! `QueueMonitor`: queues with what comes in, what waits and what goes out,
//! and how long the rest takes.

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

pub const QueueStat = struct {
    name: []const u8,
    waiting: u64 = 0,
    /// Per second.
    in_rate: f64 = 0,
    out_rate: f64 = 0,
    consumers: u32 = 0,
    /// Those that failed too often.
    dead: u64 = 0,
};

pub const QueueMonitor = struct {
    queues: []const QueueStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    shrinking_style: Style = Style.default.withFg(.green),
    growing_style: Style = Style.default.withFg(.yellow),
    stuck_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Trend = enum { steady, shrinking, growing, stuck };

    /// It is stuck when things wait and none go out.
    pub fn trend(queue: QueueStat) Trend {
        if (queue.waiting > 0 and !(queue.out_rate > 0)) return .stuck;
        const by = queue.in_rate - queue.out_rate;
        if (!(@abs(by) > 0.02 * @max(queue.in_rate, queue.out_rate))) return .steady;
        return if (by > 0) .growing else .shrinking;
    }

    /// Milliseconds until it is empty, or null when it never is.
    pub fn drainMs(queue: QueueStat) ?u64 {
        if (queue.waiting == 0) return 0;
        const by = queue.out_rate - queue.in_rate;
        if (!(by > 0)) return null;
        const ms = @as(f64, @floatFromInt(queue.waiting)) / by * 1000;
        return if (ms < 1e15) @intFromFloat(ms) else null;
    }

    /// The arrow and paging keys move, and Enter opens a queue.
    pub fn handleKey(self: *QueueMonitor, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "opened", self.queues.len, area.height);
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *QueueMonitor, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "opened", area, self.queues.len);
    }

    /// The queue to show, once.
    pub fn takeOpened(self: *QueueMonitor) ?usize {
        return rows.take(&self.opened);
    }

    pub fn render(self: QueueMonitor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.queues.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.queues, "name", area.width / 4);
        var it = rows.visible(self, self.queues.len, area);
        while (it.next()) |row| {
            const queue = self.queues[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.queues.len - 1), buf);
            const meta = self.meta_style.over(base);
            const is = trend(queue);
            const st = switch (is) {
                .steady => base,
                .shrinking => self.shrinking_style.over(base),
                .growing => self.growing_style.over(base),
                .stuck => self.stuck_style.over(base),
            };
            var scratch: [32]u8 = undefined;
            var rest = rows.column(row.rect, queue.name, names, base, buf);
            rest = rows.number(rest, format.compact(queue.in_rate, &scratch), 5, base, buf);
            rest = rows.left(rest, "/s → ", meta, buf);
            rest = rows.left(rest, switch (is) {
                .steady => " ",
                .shrinking => "▼",
                .growing => "▲",
                .stuck => "✗",
            }, st, buf);
            rest = rows.number(rest, format.compact(@floatFromInt(queue.waiting), &scratch), 5, st, buf);
            rest = rows.left(rest, "→ ", meta, buf);
            rest = rows.number(rest, format.compact(queue.out_rate, &scratch), 5, base, buf);
            rest = rows.left(rest, "/s ", meta, buf);
            if (queue.dead > 0) rest = rows.rightFmt(rest, 0, "{s} dead", .{format.compact(@floatFromInt(queue.dead), &scratch)}, self.stuck_style.over(base), buf);
            if (is == .stuck and queue.consumers == 0) {
                rows.cut(rest, "no consumer", st, buf);
            } else if (is == .growing or is == .stuck) {
                rows.cut(rest, @tagName(is), st, buf);
            } else if (queue.waiting > 0) if (drainMs(queue)) |ms| rows.cut(rows.left(rest, "empty in ", meta, buf), format.duration(ms, &scratch), base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "trends and the time until it is empty" {
    const monitor: QueueMonitor = .{ .queues = &.{
        .{ .name = "soup", .waiting = 120, .in_rate = 1, .out_rate = 3 },
        .{ .name = "tea", .waiting = 2500, .in_rate = 9, .out_rate = 2, .dead = 4 },
        .{ .name = "rice", .waiting = 8 },
    } };
    try expectRender(testing.allocator, 56, 3, monitor,
        \\soup     1 /s → ▼  120 →     3 /s empty in 1m 00s
        \\tea      9 /s → ▲ 2.5k →     2 /s growing         4 dead
        \\rice     0 /s → ✗    8 →     0 /s no consumer
    );
    try testing.expectEqual(null, QueueMonitor.drainMs(monitor.queues[1]));
}
