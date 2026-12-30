//! `BatchJobs`: asynchronous batch inference runs with completion bar, failure
//! count, and keys to inspect, retry, or cancel a batch.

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

pub const BatchJob = struct {
    name: []const u8,
    model: []const u8 = "",
    state: enum { running, completed, failed, cancelled } = .running,
    done: u64 = 0,
    failed: u64 = 0,
    total: u64 = 0,
};

pub const BatchJobs = struct {
    jobs: []const BatchJob = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No batch jobs",
    focused: bool = true,
    style: Style = .{},
    running_style: Style = Style.default.withFg(.cyan),
    ok_style: Style = Style.default.withFg(.green),
    danger_style: Style = Style.default.withFg(.red),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, cancel: usize, retry: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *BatchJobs) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects a job, `c` cancels a running one, and `r` retries a
    /// failed or cancelled one.
    pub fn handleKey(self: *BatchJobs, key: Key, area: Rect) bool {
        const n = self.jobs.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('c', .{})) {
            if (self.jobs[at].state != .running) return false;
            self.request = .{ .cancel = at };
        } else if (key.matches('r', .{})) {
            if (self.jobs[at].state == .running) return false;
            self.request = .{ .retry = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *BatchJobs, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.jobs.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: BatchJobs, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.jobs.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const names = rows.widest(self.jobs, "name", area.width / 3);
        const models = rows.widest(self.jobs, "model", area.width / 5);
        var it = rows.visible(self, self.jobs.len, area);
        while (it.next()) |row| {
            const job = self.jobs[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.jobs.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const bar_st = switch (job.state) {
                .running => .{ "◐ ", self.running_style.over(base) },
                .completed => .{ "✓ ", self.ok_style.over(base) },
                .failed => .{ "✗ ", self.danger_style.over(base) },
                .cancelled => .{ "○ ", meta },
            };
            var rest = rows.left(row.rect, mark, bar_st, buf);
            rest = rows.column(rest, job.name, names, base, buf);
            if (models > 0) rest = rows.column(rest, job.model, models, meta, buf);

            var done_buf: [32]u8 = undefined;
            var tot_buf: [32]u8 = undefined;
            const d_str = format.compact(@floatFromInt(job.done), &done_buf);
            const t_str = format.compact(@floatFromInt(job.total), &tot_buf);
            rest = rows.rightFmt(rest, 6, "{s}/{s}", .{ d_str, t_str }, meta, buf);
            if (job.failed > 0) {
                var fail_buf: [32]u8 = undefined;
                rest = rows.rightFmt(rest, 6, "{s} err", .{format.compact(@floatFromInt(job.failed), &fail_buf)}, self.danger_style.over(base), buf);
            }
            if (rest.isEmpty()) continue;
            const part = if (job.total > 0) @as(f64, @floatFromInt(@min(job.done, job.total))) / @as(f64, @floatFromInt(job.total)) else 0;
            rows.bar(rest, part, bar_st, self.track_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "batch job bars, errors and cancellation" {
    var batch: BatchJobs = .{ .jobs = &.{
        .{ .name = "menu-translate", .model = "sonnet", .state = .running, .done = 600, .total = 1_000 },
        .{ .name = "review-tags", .model = "haiku", .state = .failed, .done = 400, .failed = 12, .total = 1_000 },
    } };
    const area: Rect = .init(0, 0, 54, 2);
    try testing.expect(batch.handleKey(.{ .code = .{ .char = 'c' } }, area));
    try testing.expectEqual(BatchJobs.Request{ .cancel = 0 }, batch.takeRequest().?);
    try testing.expect(batch.handleKey(.{ .code = .down }, area));
    try testing.expect(batch.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(BatchJobs.Request{ .retry = 1 }, batch.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, batch, "");
    try expectRender(testing.allocator, 1, 1, BatchJobs{}, "N");
}
