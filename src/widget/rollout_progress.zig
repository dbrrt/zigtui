//! `RolloutProgress`: a new version taking over from the old one, instance
//! by instance, with the steps where it waits.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const RolloutStep = struct {
    /// Up to how many percent of the instances.
    percent: u8,
    label: []const u8 = "",
};

pub const RolloutProgress = struct {
    old_version: []const u8 = "",
    new_version: []const u8 = "",
    /// Instances in all, and how many run the new version.
    total: u32 = 0,
    ready: u32 = 0,
    /// They run the new version, but do not answer yet.
    starting: u32 = 0,
    failed: u32 = 0,
    steps: []const RolloutStep = &.{},
    state: enum { running, paused, done, rolling_back } = .running,
    style: Style = .{},
    new_style: Style = Style.default.withFg(.green),
    starting_style: Style = Style.default.withFg(.yellow),
    failed_style: Style = Style.default.withFg(.red),
    old_style: Style = Style.default.withDim(),

    /// The step it is at, or null after the last one.
    pub fn currentStep(self: RolloutProgress) ?usize {
        for (self.steps, 0..) |step, i| {
            if (@as(u64, self.ready) * 100 < @as(u64, step.percent) * self.total) return i;
        }
        return null;
    }

    pub fn render(self: RolloutProgress, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const old = self.old_style.over(self.style);
        const new = self.new_style.over(self.style);
        var rest = rows.rowRect(area, 0);
        rest = rows.right(rest, switch (self.state) {
            .running => "◐ rolling out",
            .paused => "‖ paused",
            .done => "✓ done",
            .rolling_back => "◀ rolling back",
        }, 8, if (self.state == .done) new else self.starting_style.over(self.style), buf);
        rest = rows.left(rest, self.old_version, old, buf);
        rest = rows.left(rest, " → ", old, buf);
        rows.cut(rest, self.new_version, new, buf);
        if (area.height < 2 or self.total == 0) return;

        // The parts share the row by the largest first cells, so that few
        // failures are still seen.
        const row = rows.rowRect(area, 1);
        const width: u16 = @intCast(@min(row.width, @as(u64, self.total) * 2));
        const parts = [_]struct { u32, []const u8, Style }{
            .{ self.ready, "█", new },
            .{ self.starting, "▒", self.starting_style.over(self.style) },
            .{ self.failed, "╳", self.failed_style.over(self.style) },
        };
        buf.fill(rows.first(row, width), "░", old);
        var at: u64 = 0;
        var x: u16 = 0;
        for (parts) |part| {
            const n, const symbol, const st = part;
            if (n == 0) continue;
            at = @min(at + n, self.total);
            const to: u16 = @min(width, @max(x +| 1, @as(u16, @intCast(at * width / self.total))));
            buf.fill(rows.first(rows.skip(row, x), to - x), symbol, st);
            x = to;
        }
        if (area.height > 2) self.renderSteps(rows.rowRect(area, 2), width, buf);
        if (area.height < 4) return;
        rest = rows.leftFmt(rows.rowRect(area, area.height - 1), "{d}/{d} ready", .{ self.ready, self.total }, self.style, buf);
        if (self.starting > 0) rest = rows.leftFmt(rest, "  {d} starting", .{self.starting}, self.starting_style.over(self.style), buf);
        if (self.failed > 0) _ = rows.leftFmt(rest, "  {d} failed", .{self.failed}, self.failed_style.over(self.style), buf);
    }

    fn renderSteps(self: RolloutProgress, row: Rect, width: u16, buf: *Buffer) void {
        const current = self.currentStep() orelse self.steps.len;
        var free: u16 = 0;
        for (self.steps, 0..) |step, i| {
            const x = @min(@as(u16, @min(step.percent, 100)) * @as(u32, width) / 100, row.width -| 1);
            if (x < free) continue;
            const st = if (i == current) self.starting_style else if (i < current) self.new_style else self.old_style;
            const spot = rows.skip(row, x);
            const next = rows.leftFmt(spot, "{s}{d}%{s}{s}", .{ if (i < current) "✓" else "▴", step.percent, if (step.label.len > 0) " " else "", step.label }, st.over(self.style), buf);
            free = next.x - row.x + 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "parts of the bar and the step it is at" {
    var rollout: RolloutProgress = .{ .old_version = "v1", .new_version = "v2", .total = 10, .ready = 3, .starting = 1, .failed = 1, .steps = &.{ .{ .percent = 10 }, .{ .percent = 50, .label = "ask" } } };
    try testing.expectEqual(1, rollout.currentStep());
    try expectRender(testing.allocator, 30, 4, rollout,
        \\v1 → v2          ◐ rolling out
        \\██████▒▒╳╳░░░░░░░░░░
        \\  ✓10%    ▴50% ask
        \\3/10 ready  1 starting  1 fail
    );
    rollout.ready = 10;
    try testing.expectEqual(null, rollout.currentStep());
}
