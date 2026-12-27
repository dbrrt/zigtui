//! `ProgressGroup`: several tasks with a bar each, and their total, rate and
//! time left.

const bars = @import("../bars.zig");
const format = @import("../format.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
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

pub const ProgressTask = struct {
    label: []const u8,
    done: u64 = 0,
    /// 0 while it is not known.
    total: u64 = 0,
    state: enum { waiting, running, success, failure } = .running,
};

pub const ProgressGroup = struct {
    tasks: []const ProgressTask,
    /// First visible task.
    offset: usize = 0,
    /// How to write amounts.
    unit: enum { count, bytes } = .count,
    /// Time since the start, for the rate and the time left. Null for none.
    elapsed_ms: ?u64 = null,
    /// Show a last row with the sum of all.
    show_total: bool = true,
    style: Style = .{},
    filled_style: Style = Style.default.withFg(.blue),
    unfilled_style: Style = Style.default.withDim(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),
    value_style: Style = Style.default.withDim(),

    pub fn height(self: ProgressGroup) u16 {
        return std.math.lossyCast(u16, self.tasks.len) +| @intFromBool(self.show_total);
    }

    pub const Total = struct { done: u64 = 0, total: u64 = 0, finished: usize = 0 };

    pub fn sum(self: ProgressGroup) Total {
        var out: Total = .{};
        for (self.tasks) |task| {
            // What failed is not going to be done.
            out.done +|= task.done;
            out.total +|= if (task.state == .failure) task.done else @max(task.total, task.done);
            if (task.state == .success or task.state == .failure) out.finished += 1;
        }
        return out;
    }

    /// Milliseconds until everything is done at the rate so far, or null
    /// when that cannot be said.
    pub fn timeLeft(self: ProgressGroup) ?u64 {
        const elapsed = self.elapsed_ms orelse return null;
        const all = self.sum();
        if (all.done == 0 or all.total <= all.done) return null;
        return std.math.lossyCast(u64, @as(u128, all.total - all.done) * elapsed / all.done);
    }

    pub fn render(self: ProgressGroup, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const with_total = self.show_total and area.height > 1;
        const rows = area.height - @intFromBool(with_total);
        var label_width: u16 = 0;
        for (self.tasks) |task| label_width = @max(label_width, text.width(task.label));
        label_width = @min(label_width, area.width / 3);

        for (self.tasks[@min(self.offset, self.tasks.len)..], 0..) |task, i| {
            if (i >= rows) break;
            const symbol, const st = switch (task.state) {
                .waiting => .{ "·", self.unfilled_style },
                .running => .{ "▸", self.filled_style },
                .success => .{ "✓", self.success_style },
                .failure => .{ "✗", self.error_style },
            };
            const y = area.y + @as(u16, @intCast(i));
            _ = buf.setString(area.x, y, symbol, area.width, st);
            if (area.width <= 2) continue;
            (Content{ .text = task.label }).draw(.init(area.x + 2, y, @min(label_width, area.width - 2), 1), buf, self.style, .left, "…");
            var scratch: [48]u8 = undefined;
            const value = switch (task.state) {
                .waiting => "waiting",
                .failure => "failed",
                else => if (task.total == 0) self.amount(task.done, &scratch) else percent(task.done, task.total, &scratch),
            };
            self.renderBar(.init(area.x, y, area.width, 1), label_width +| 3, value, 7, task.done, task.total, st, buf);
        }
        if (with_total) self.renderTotal(.init(area.x, area.y + @min(rows, std.math.lossyCast(u16, self.tasks.len -| self.offset)), area.width, 1), label_width, buf);
    }

    fn renderTotal(self: ProgressGroup, row: Rect, label_width: u16, buf: *Buffer) void {
        const all = self.sum();
        var out: [160]u8 = undefined;
        var w: std.Io.Writer = .fixed(&out);
        self.describe(&w, all) catch {};
        var scratch: [32]u8 = undefined;
        const counted = std.fmt.bufPrint(&scratch, "{d}/{d}", .{ all.finished, self.tasks.len }) catch unreachable;
        _ = buf.setString(row.x +| 2, row.y, counted, row.width -| 2, self.style);
        const from = @max(label_width, text.width(counted)) +| 3;
        self.renderBar(row, from, w.buffered(), 0, all.done, all.total, self.filled_style, buf);
    }

    fn describe(self: ProgressGroup, w: *std.Io.Writer, all: Total) !void {
        var scratch: [48]u8 = undefined;
        try w.writeAll(self.amount(all.done, &scratch));
        try w.print("/{s}", .{self.amount(all.total, &scratch)});
        const elapsed = self.elapsed_ms orelse return;
        if (elapsed == 0) return;
        const rate = std.math.lossyCast(u64, @as(u128, all.done) * 1000 / elapsed);
        try w.print(" {s}/s", .{self.amount(rate, &scratch)});
        if (self.timeLeft()) |ms| try w.print(" {s} left", .{format.duration(ms, &scratch)});
    }

    /// The bar from column `from` on, with the value at its right.
    fn renderBar(self: ProgressGroup, row: Rect, from: u16, value: []const u8, least: u16, done: u64, total: u64, st: Style, buf: *Buffer) void {
        if (from >= row.width) return;
        const value_width = text.width(value);
        const taken = @max(value_width, least) +| 1;
        const room = row.width - from;
        // Without room for a bar the value goes in its place.
        const bar_width = if (room > taken + 3) room - taken else 0;
        const at: u16 = if (bar_width > 0) row.right() - value_width else row.x + from;
        _ = buf.setString(at, row.y, value, row.right() - at, self.value_style);
        const lane: Rect = .init(row.x + from, row.y, bar_width, 1);
        buf.fill(lane, "─", self.unfilled_style);
        const full: u16 = @intCast(bars.scale(@min(done, total), total, bar_width));
        buf.fill(.init(lane.x, lane.y, full, lane.height), "━", st);
    }

    fn amount(self: ProgressGroup, n: u64, out: []u8) []const u8 {
        if (self.unit == .bytes) return format.size(n, out);
        return std.fmt.bufPrint(out, "{d}", .{n}) catch unreachable;
    }

    fn percent(done: u64, total: u64, out: []u8) []const u8 {
        return std.fmt.bufPrint(out, "{d}%", .{@as(u128, @min(done, total)) * 100 / total}) catch unreachable;
    }
};

test "tasks, their total and the time left" {
    const testing = std.testing;
    const group: ProgressGroup = .{
        .tasks = &.{
            .{ .label = "broth", .done = 40, .total = 40, .state = .success },
            .{ .label = "noodles", .done = 10, .total = 40 },
            .{ .label = "egg", .total = 20, .state = .waiting },
        },
        .elapsed_ms = 5000,
    };
    try @import("../testing.zig").expectRender(testing.allocator, 42, 4, group,
        \\✓ broth   ━━━━━━━━━━━━━━━━━━━━━━━━    100%
        \\▸ noodles ━━━━━━──────────────────     25%
        \\· egg     ──────────────────────── waiting
        \\  1/3     ━━━━━━────── 50/100 10/s 5s left
    );
    try testing.expectEqual(5000, group.timeLeft());
    try testing.expectEqual(4, group.height());
    for (0..30) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        group.render(buf.area, &buf);
        (ProgressGroup{ .tasks = &.{}, .unit = .bytes }).render(buf.area, &buf);
    };
}
