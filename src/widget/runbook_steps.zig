//! `RunbookSteps`: operational runbook checklist mixing automated commands and
//! manual verification steps with execution state and duration.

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

pub const RunbookStep = struct {
    title: []const u8,
    command: []const u8 = "",
    state: enum { pending, running, done, failed, skipped } = .pending,
    manual: bool = false,
    duration_ms: u64 = 0,
};

pub const RunbookSteps = struct {
    steps: []const RunbookStep = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No runbook steps",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    running_style: Style = Style.default.withFg(.cyan),
    danger_style: Style = Style.default.withFg(.red),
    command_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { run: usize, toggle_done: usize, skip: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *RunbookSteps) ?Request {
        return rows.take(&self.request);
    }

    /// Number of steps marked done.
    pub fn doneCount(self: RunbookSteps) usize {
        var n: usize = 0;
        for (self.steps) |step| {
            if (step.state == .done) n += 1;
        }
        return n;
    }

    /// Enter or `r` runs an automated step (or toggles a manual one), Space
    /// toggles completion, and `s` skips a step.
    pub fn handleKey(self: *RunbookSteps, key: Key, area: Rect) bool {
        const n = self.steps.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter) or key.matches('r', .{})) {
            self.request = if (self.steps[at].manual) .{ .toggle_done = at } else .{ .run = at };
        } else if (key.matches(' ', .{})) {
            self.request = .{ .toggle_done = at };
        } else if (key.matches('s', .{})) {
            self.request = .{ .skip = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click runs or toggles, and the wheel scrolls.
    pub fn handleMouse(self: *RunbookSteps, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.steps.len);
        if (hit == .row and event.clicks == 2) {
            self.request = if (self.steps[hit.row].manual) .{ .toggle_done = hit.row } else .{ .run = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: RunbookSteps, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.steps.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        var it = rows.visible(self, self.steps.len, area);
        while (it.next()) |row| {
            const step = self.steps[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.steps.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const mark_st = switch (step.state) {
                .done => .{ "✓ ", self.ok_style.over(base) },
                .running => .{ "◐ ", self.running_style.over(base) },
                .failed => .{ "✗ ", self.danger_style.over(base) },
                .skipped => .{ "↷ ", meta },
                .pending => .{ if (step.manual) "☐ " else "▸ ", meta },
            };
            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.leftFmt(rest, "{d}. ", .{row.index + 1}, meta, buf);
            if (step.duration_ms > 0) {
                var dur_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(step.duration_ms, &dur_buf), 8, meta, buf);
            }
            if (step.manual) {
                rest = rows.right(rest, "manual", 8, meta, buf);
            } else if (step.command.len > 0) {
                rest = rows.right(rest, step.command, 10, self.command_style.over(base), buf);
            }
            rows.cut(rest, step.title, if (step.state == .skipped) meta else base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "runbook manual vs automated steps and execution keys" {
    var book: RunbookSteps = .{ .steps = &.{
        .{ .title = "Drain replica traffic", .command = "lb drain", .state = .done, .duration_ms = 4_000 },
        .{ .title = "Verify kitchen queue empty", .manual = true, .state = .running },
        .{ .title = "Promote standby primary", .command = "pg_ctl promote", .state = .pending },
    } };
    try testing.expectEqual(@as(usize, 1), book.doneCount());
    try expectRender(testing.allocator, 48, 3, book,
        \\✓ 1. Drain replica traffic           lb drain 4s
        \\◐ 2. Verify kitchen queue empty           manual
        \\▸ 3. Promote standby primary      pg_ctl promote
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(book.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(RunbookSteps.Request{ .run = 0 }, book.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, book, "");
    try expectRender(testing.allocator, 1, 1, RunbookSteps{}, "N");
}
