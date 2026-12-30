//! `PipelineView`: the stages of a build from left to right, with their jobs
//! below each other.

const std = @import("std");
const Level = @import("badge.zig").Level;
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PipelineJob = struct {
    name: []const u8,
    level: Level = .neutral,
    running: bool = false,
    /// Such as `1m 04s`.
    note: []const u8 = "",
};

pub const PipelineStage = struct { name: []const u8, jobs: []const PipelineJob = &.{} };

pub const PipelineView = struct {
    stages: []const PipelineStage = &.{},
    stage: usize = 0,
    job: usize = 0,
    opened: ?Position = null,
    /// Columns of a stage. They scroll sideways when there is no room.
    stage_width: u16 = 18,
    focused: bool = true,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    line_style: Style = Style.default.withDim(),
    running_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    pub const Position = struct { stage: usize, job: usize };
    const link = 4;

    /// The job whose log to show, once.
    pub fn takeOpened(self: *PipelineView) ?Position {
        return rows.take(&self.opened);
    }

    fn current(self: PipelineView) ?Position {
        if (self.stages.len == 0) return null;
        const stage = @min(self.stage, self.stages.len - 1);
        return .{ .stage = stage, .job = @min(self.job, self.stages[stage].jobs.len -| 1) };
    }

    fn wide(self: PipelineView) u16 {
        return std.math.clamp(self.stage_width, 4, 200);
    }

    /// The first stage and job on screen, so that the selected one is.
    fn first(self: PipelineView, area: Rect) Position {
        const at = self.current() orelse return .{ .stage = 0, .job = 0 };
        const across = @max(1, (area.width +| link) / (self.wide() + link));
        return .{ .stage = at.stage -| (across - 1), .job = at.job -| (area.height -| 2) };
    }

    /// The arrow keys go from job to job, and Enter opens one.
    pub fn handleKey(self: *PipelineView, key: Key) bool {
        if (!self.focused) return false;
        const at = self.current() orelse return false;
        switch (key.code) {
            .left => self.stage = at.stage -| 1,
            .right => self.stage = @min(at.stage + 1, self.stages.len - 1),
            .up => self.job = at.job -| 1,
            .down => self.job = @min(at.job + 1, self.stages[at.stage].jobs.len -| 1),
            .enter => {
                if (self.stages[at.stage].jobs.len == 0) return false;
                self.opened = at;
            },
            else => return false,
        }
        return true;
    }

    /// A click selects a job, and a double click opens it.
    pub fn handleMouse(self: *PipelineView, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position()) or event.row == area.y) return false;
        const from = self.first(area);
        const pitch = self.wide() + link;
        const stage = from.stage + (event.col - area.x) / pitch;
        const job = event.row - area.y - 1 + if (stage == self.current().?.stage) from.job else 0;
        if ((event.col - area.x) % pitch >= self.wide() or stage >= self.stages.len or job >= self.stages[stage].jobs.len) return false;
        self.stage = stage;
        self.job = job;
        if (event.clicks == 2) self.opened = .{ .stage = stage, .job = job };
        return true;
    }

    pub fn render(self: PipelineView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const at = self.current() orelse return;
        const from = self.first(area);
        var x: usize = 0;
        for (self.stages[from.stage..], from.stage..) |stage, i| {
            if (x >= area.width) break;
            const column = rows.first(rows.skip(area, x), self.wide());
            rows.cut(rows.rowRect(column, 0), stage.name, self.heading_style.over(self.style), buf);
            const skipped = if (i == at.stage) from.job else 0;
            const shown = @min(stage.jobs.len - skipped, area.height - 1);
            for (stage.jobs[skipped..][0..shown], 0..) |job, k| {
                const row = rows.rowRect(column, k + 1);
                self.renderJob(job, i == at.stage and k + skipped == at.job, row, buf);
            }
            x += self.wide();
            if (i + 1 < self.stages.len and x + link <= area.width) self.renderLink(rows.first(rows.skip(area, x), link), shown, self.stages[i + 1].jobs.len, buf);
            x += link;
        }
    }

    fn renderJob(self: PipelineView, job: PipelineJob, is_current: bool, row: Rect, buf: *Buffer) void {
        const base = rows.start(self, row, is_current, buf);
        const mark = if (job.running) self.running_style else Style.default.withFg(job.level.color());
        const rest = rows.left(row, if (job.running) "◐" else job.level.symbol(), mark.over(base), buf);
        rows.cut(rows.right(rows.skip(rest, 1), job.note, @min(text.width(job.name), 6), self.line_style.over(base), buf), job.name, base, buf);
    }

    /// Jobs of a stage come together in one line and part again.
    fn renderLink(self: PipelineView, area: Rect, before: usize, after: usize, buf: *Buffer) void {
        const st = self.line_style.over(self.style);
        for (1..area.height) |y| {
            const in = y <= before;
            const out = y <= after;
            if (!in and !out) break;
            const more = y < @max(before, after);
            const row = rows.rowRect(area, y);
            const knot = if (y == 1)
                (if (more) "┬" else "─")
            else if (in and out) (if (more) "┼" else "┴") else if (in) (if (more) "┤" else "╯") else (if (more) "├" else "╰");
            _ = rows.left(row, if (in) " ─" else "  ", st, buf);
            _ = rows.left(rows.skip(row, 2), knot, st, buf);
            if (out) _ = rows.left(rows.skip(row, 3), "─", st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stages with lines between them" {
    var view: PipelineView = .{ .stage_width = 7, .stages = &.{
        .{ .name = "Prep", .jobs = &.{.{ .name = "wash", .level = .success }} },
        .{ .name = "Cook", .jobs = &.{ .{ .name = "soup", .running = true }, .{ .name = "rice" } } },
        .{ .name = "Serve", .jobs = &.{.{ .name = "carry" }} },
    } };
    try expectRender(testing.allocator, 29, 3, view,
        \\Prep       Cook       Serve
        \\✓ wash  ─┬─◐ soup  ─┬─• carry
        \\         ╰─• rice  ─╯
    );
    _ = view.handleKey(.{ .code = .right });
    _ = view.handleKey(.{ .code = .down });
    _ = view.handleKey(.{ .code = .enter });
    try testing.expectEqual(PipelineView.Position{ .stage = 1, .job = 1 }, view.takeOpened().?);
    try testing.expect(view.handleMouse(.{ .col = 1, .row = 1, .button = .left, .action = .press }, .init(0, 0, 29, 3)));
    try testing.expectEqual(0, view.stage);
}
