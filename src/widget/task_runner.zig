//! `TaskRunner`: tasks that run side by side, each with the end of what it
//! wrote.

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

pub const RunnerTask = struct {
    name: []const u8,
    state: State = .waiting,
    elapsed_ms: u64 = 0,
    /// All it wrote. The last lines are shown.
    output: []const u8 = "",

    pub const State = enum { waiting, running, done, failed, stopped };
};

pub const TaskRunner = struct {
    tasks: []const RunnerTask = &.{},
    selected: usize = 0,
    request: ?Request = null,
    /// Lines of output of a task that runs or failed.
    tail: u16 = 2,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    done_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { restart: usize, stop: usize, open: usize };

    /// What was asked for, once.
    pub fn takeRequest(self: *TaskRunner) ?Request {
        return rows.take(&self.request);
    }

    fn lines(self: TaskRunner, i: usize) usize {
        const task = self.tasks[i];
        const body = std.mem.trimEnd(u8, task.output, "\n");
        if (body.len == 0 or (task.state != .running and task.state != .failed)) return 1;
        return 1 + @min(self.tail, std.mem.count(u8, body, "\n") + 1);
    }

    /// The first task on screen, so that the selected one is.
    fn firstTask(self: TaskRunner, height: u16) usize {
        const at = @min(self.selected, self.tasks.len -| 1);
        var first = at;
        var used = if (self.tasks.len == 0) 0 else self.lines(at);
        while (first > 0 and used + self.lines(first - 1) <= height) : (first -= 1) used += self.lines(first - 1);
        return first;
    }

    /// Up and Down go from task to task. `r` starts one again, `s` stops it
    /// and Enter opens all it wrote.
    pub fn handleKey(self: *TaskRunner, key: Key) bool {
        if (!self.focused or self.tasks.len == 0) return false;
        const at = @min(self.selected, self.tasks.len - 1);
        const active = self.tasks[at].state == .running;
        if (key.is(.up)) {
            self.selected = at -| 1;
        } else if (key.is(.down)) {
            self.selected = @min(at + 1, self.tasks.len - 1);
        } else if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('r', .{})) {
            self.request = .{ .restart = at };
        } else if (key.matches('s', .{}) and active) {
            self.request = .{ .stop = at };
        } else return false;
        return true;
    }

    /// A click selects a task, and a double click opens it.
    pub fn handleMouse(self: *TaskRunner, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position())) return false;
        var y: usize = area.y;
        for (self.firstTask(area.height)..self.tasks.len) |i| {
            y += self.lines(i);
            if (event.row >= y) continue;
            self.selected = i;
            if (event.clicks == 2) self.request = .{ .open = i };
            return true;
        }
        return false;
    }

    pub fn render(self: TaskRunner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.tasks.len == 0) return;
        buf.fill(area, " ", self.style);
        var y: usize = 0;
        for (self.firstTask(area.height)..self.tasks.len) |i| {
            if (y >= area.height) return;
            const task = self.tasks[i];
            const base = rows.start(self, rows.rowRect(area, y), i == @min(self.selected, self.tasks.len - 1), buf);
            const st = switch (task.state) {
                .waiting, .stopped => self.meta_style,
                .running => self.running_style,
                .done => self.done_style,
                .failed => self.failed_style,
            };
            var rest = rows.left(rows.rowRect(area, y), switch (task.state) {
                .waiting => "○",
                .running => "◐",
                .done => "✓",
                .failed => "✗",
                .stopped => "■",
            }, st.over(base), buf);
            var scratch: [32]u8 = undefined;
            if (task.state != .waiting) rest = rows.right(rest, format.duration(task.elapsed_ms, &scratch), 8, self.meta_style.over(base), buf);
            rows.cut(rows.skip(rest, 1), task.name, self.name_style.over(base), buf);
            y += 1;

            const n = self.lines(i) - 1;
            const body = std.mem.trimEnd(u8, task.output, "\n");
            // Goes back as many lines as there is room for.
            var start = body.len + 1;
            for (0..n) |_| start = if (std.mem.lastIndexOfScalar(u8, body[0 .. start - 1], '\n')) |at| at + 1 else 0;
            var it = std.mem.splitScalar(u8, body[@min(start, body.len)..], '\n');
            for (0..n) |_| {
                if (y >= area.height) return;
                rows.cut(rows.left(rows.rowRect(area, y), "│ ", st.over(self.style), buf), std.mem.trimEnd(u8, it.next() orelse break, "\r"), self.meta_style.over(self.style), buf);
                y += 1;
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the end of the output, and requests" {
    var runner: TaskRunner = .{ .tasks = &.{
        .{ .name = "wash", .state = .done, .elapsed_ms = 900, .output = "clean" },
        .{ .name = "cook", .state = .running, .elapsed_ms = 65_000, .output = "one\ntwo\nthree\n" },
        .{ .name = "serve" },
    } };
    try expectRender(testing.allocator, 20, 5, runner,
        \\✓ wash         900ms
        \\◐ cook        1m 05s
        \\│ two
        \\│ three
        \\○ serve
    );
    try testing.expect(!runner.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(runner.handleMouse(.{ .col = 2, .row = 3, .button = .left, .action = .press }, .init(0, 0, 20, 5)));
    try testing.expect(runner.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(TaskRunner.Request{ .stop = 1 }, runner.takeRequest().?);
}
