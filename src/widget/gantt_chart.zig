//! `GanttChart`: tasks on a time axis, with what they wait for.

const block = @import("block.zig");
const canvas = @import("canvas.zig");
const Axis = canvas.Axis;
const Chart = canvas.Chart;
const Viewport = @import("../viewport.zig").Viewport;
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

pub const GanttTask = struct {
    name: []const u8,
    /// In any unit, such as days since the start of the project.
    start: f64,
    end: f64,
    /// Part that is done, from 0 to 1.
    progress: f64 = 0,
    /// Indexes of the tasks that must end first.
    after: []const usize = &.{},
    style: Style = .{},
};

pub const GanttChart = struct {
    tasks: []const GanttTask,
    /// Defaults to the range of the tasks.
    bounds: ?[2]f64 = null,
    axis: Axis = .{},
    /// Draws a line at this time.
    now: ?f64 = null,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    label_width: u16 = 16,
    label_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    border_style: Style = Style.default.withDim(),
    now_style: Style = Style.default.withFg(.red),

    fn range(self: *const GanttChart) [2]f64 {
        if (self.bounds) |bounds| return bounds;
        if (self.axis.bounds) |bounds| return bounds;
        var lo = std.math.inf(f64);
        var hi = -std.math.inf(f64);
        for (self.tasks) |task| {
            lo = @min(lo, task.start);
            hi = @max(hi, task.end);
        }
        return canvas.usableRange(lo, hi);
    }

    fn rows(area: Rect) u16 {
        return if (area.height > 3) area.height - 2 else area.height;
    }

    fn view(self: *const GanttChart, area: Rect) Viewport {
        return .{ .total = self.tasks.len, .height = rows(area), .offset = self.offset };
    }

    /// Up, Down, paging, Home and End move. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *GanttChart, key: Key, area: Rect) bool {
        if (!self.focused or self.tasks.len == 0) return false;
        self.selected = self.view(area).moved(self.selected, Viewport.Move.fromKey(key) orelse return false);
        self.offset = self.view(area).reveal(self.selected);
        return true;
    }

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *GanttChart, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (event.scrolled(self.offset, self.view(area).maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        self.selected = self.view(area).rowAt(.init(area.x, area.y, area.width, rows(area)), event.position()) orelse return false;
        return true;
    }

    pub fn render(self: GanttChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.tasks.len == 0) return;
        const gutter = @min(self.label_width +| 1, area.width / 2);
        const bounds = self.range();
        const frame: Chart = .{ .x_axis = self.axis, .axis_style = self.border_style };
        const plot = frame.renderAxes(.init(area.x + gutter, area.y, area.width - gutter, area.height), bounds, .{ 0, 1 }, buf);
        if (self.now) |now| if (now >= bounds[0] and now <= bounds[1])
            buf.fill(.init(@min(column(now, bounds, plot), plot.right() - 1), plot.y, 1, plot.height), "┊", self.now_style);

        const end = @min(self.offset +| plot.height, self.tasks.len);
        for ([_]bool{ false, true }) |arrows| for (self.tasks, 0..) |task, i| for (task.after) |before| {
            if (before >= self.tasks.len or before == i) continue;
            if (arrows) self.renderArrow(before, i, bounds, plot, buf) else self.renderLink(before, i, bounds, plot, buf);
        };
        for (@min(self.offset, end)..end) |i| {
            const task = self.tasks[i];
            const y = plot.y + @as(u16, @intCast(i - self.offset));
            const here = self.focused and i == self.selected;
            const label: Rect = .init(area.x, y, gutter -| 1, 1);
            const label_style = if (here) self.selected_style else self.label_style;
            if (here) buf.fill(label, " ", label_style);
            (Content{ .text = task.name }).draw(label, buf, label_style, .left, "…");
            const span = bar(task, bounds, plot);
            const st = canvas.seriesStyle(task.style, i);
            buf.fill(.init(span[0], y, span[1] - span[0], 1), "░", st);
            const done: u16 = @intFromFloat(@round(canvas.position(task.progress, .{ 0, 1 }) * @as(f64, @floatFromInt(span[1] - span[0]))));
            buf.fill(.init(span[0], y, done, 1), "█", st);
        }
    }

    fn column(value: f64, bounds: [2]f64, plot: Rect) u16 {
        return plot.x + @as(u16, @intFromFloat(@round(canvas.position(value, bounds) * @as(f64, @floatFromInt(plot.width)))));
    }

    /// First column, and the one after the last. Never empty in the range.
    fn bar(task: GanttTask, bounds: [2]f64, plot: Rect) [2]u16 {
        if (task.end < bounds[0] or task.start > bounds[1]) return .{ plot.x, plot.x };
        const from = @min(column(task.start, bounds, plot), plot.right() - 1);
        return .{ from, @max(column(task.end, bounds, plot), from + 1) };
    }

    /// A line from the end of one task to the start of another.
    fn renderLink(self: GanttChart, before: usize, after: usize, bounds: [2]f64, plot: Rect, buf: *Buffer) void {
        const a = bar(self.tasks[before], bounds, plot);
        const b = bar(self.tasks[after], bounds, plot);
        if (a[0] == a[1] or b[0] == b[1]) return;
        const down = after > before;
        // Beside the first task and into the second from the left, or right
        // down when there is no room to go around.
        const beside = b[0] > a[1] + 1;
        const x = if (beside) a[1] else b[0];
        const lo = @min(before, after);
        const hi = @max(before, after);
        for (lo..hi + 1) |row| {
            if (row < self.offset or row - self.offset >= plot.height) continue;
            const y = plot.y + @as(u16, @intCast(row - self.offset));
            if (row == before) {
                if (beside) join(buf, x, y, if (down) 12 else 9, self.border_style);
            } else if (row == after) {
                if (!beside) continue;
                join(buf, x, y, if (down) 3 else 6, self.border_style);
                for (x + 1..b[0] - 1) |i| join(buf, @intCast(i), y, 10, self.border_style);
            } else join(buf, x, y, 5, self.border_style);
        }
    }

    /// Where a link ends. Drawn after all links, so that none covers it.
    fn renderArrow(self: GanttChart, before: usize, after: usize, bounds: [2]f64, plot: Rect, buf: *Buffer) void {
        const a = bar(self.tasks[before], bounds, plot);
        const b = bar(self.tasks[after], bounds, plot);
        if (a[0] == a[1] or b[0] == b[1]) return;
        const down = after > before;
        const beside = b[0] > a[1] + 1;
        if (!beside and @max(before, after) - @min(before, after) < 2) return;
        const row = if (beside) after else if (down) after - 1 else after + 1;
        if (row < self.offset or row - self.offset >= plot.height) return;
        const symbol = if (beside) "▶" else if (down) "▼" else "▲";
        _ = buf.setCell(if (beside) b[0] - 1 else b[0], plot.y + @as(u16, @intCast(row - self.offset)), symbol, self.border_style);
    }

    fn join(buf: *Buffer, x: u16, y: u16, sides: u4, style: Style) void {
        if (!buf.area.contains(.{ .x = x, .y = y })) return;
        _ = buf.setCell(x, y, block.joinLines(buf.getCell(x, y).bytes(), block.lineTo(sides)), style);
    }
};

test "tasks, their progress and what they wait for" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var gantt: GanttChart = .{
        .tasks = &.{
            .{ .name = "Shop", .start = 0, .end = 4, .progress = 1 },
            .{ .name = "Chop", .start = 4, .end = 8, .progress = 0.5, .after = &.{0} },
            .{ .name = "Cook", .start = 12, .end = 20, .after = &.{ 0, 1 } },
        },
        .label_width = 5,
        .focused = true,
    };
    try expectRender(testing.allocator, 26, 3, gantt,
        \\Shop  ████╮
        \\Chop      ██░░╮
        \\Cook      ╰───┴──▶░░░░░░░░
    );
    const area: Rect = .init(0, 0, 26, 2);
    _ = gantt.handleKey(.{ .code = .end }, area);
    try testing.expectEqual(1, gantt.offset);
    try testing.expect(gantt.handleMouse(.{ .col = 1, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(1, gantt.selected);
    gantt.now = 7;
    for (0..12) |w| for (0..6) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        gantt.offset = h % 3;
        gantt.render(buf.area, &buf);
    };
}
