//! `CronList`: jobs that run at set times, with the hours of the day they run
//! in and how the last run went.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CronJob = struct {
    name: []const u8,
    /// Such as `0 */6 * * *`, or in words.
    schedule: []const u8 = "",
    /// The minutes of the day it starts at.
    minutes: []const u16 = &.{},
    last: enum { never, ok, failed, running } = .never,
    enabled: bool = true,
};

pub const CronList = struct {
    jobs: []const CronJob = &.{},
    /// The minute of the day it is now.
    now: ?u16 = null,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    run_style: Style = Style.default.withFg(.blue),
    now_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { run: usize, toggle: usize, open: usize };
    const day = 24 * 60;

    /// What was asked for, once.
    pub fn takeRequest(self: *CronList) ?Request {
        return rows.take(&self.request);
    }

    /// Minutes until a job runs, today or tomorrow.
    pub fn untilNext(self: CronList, i: usize) ?u16 {
        const now = (self.now orelse return null) % day;
        var best: ?u16 = null;
        for (self.jobs[i].minutes) |minute| {
            const wait = (minute % day + day - now) % day;
            best = @min(best orelse wait, wait);
        }
        return if (self.jobs[i].enabled) best else null;
    }

    fn list(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    /// `r` runs a job now, Space turns it on or off, and Enter opens it.
    pub fn handleKey(self: *CronList, key: Key, area: Rect) bool {
        const n = self.jobs.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('r', .{})) {
            self.request = .{ .run = at };
        } else if (key.matches(' ', .{})) {
            self.request = .{ .toggle = at };
        } else return rows.handleKey(self, key, n, list(area).height);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *CronList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, list(area), self.jobs.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    pub fn render(self: CronList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.jobs.len == 0) return;
        buf.fill(area, " ", self.style);
        const inside = list(area);
        const names = rows.widest(self.jobs, "name", area.width / 4);
        const times = rows.widest(self.jobs, "schedule", area.width / 4);
        // As wide as it can be with a whole number of columns for some hours.
        const left = area.width -| (names + times + 12);
        const width: u16 = if (left >= 48) 48 else if (left >= 24) 24 else if (left >= 12) 12 else 0;
        const strip_x = names + times + 4;
        const meta = self.meta_style.over(self.style);
        if (inside.height < area.height and width > 0) for (0..4) |q| {
            _ = rows.leftFmt(rows.first(rows.skip(rows.rowRect(area, 0), strip_x + q * width / 4), 2), "{d:0>2}", .{q * 6}, meta, buf);
        };
        var it = rows.visible(self, self.jobs.len, inside);
        while (it.next()) |row| {
            const job = self.jobs[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.jobs.len - 1), buf);
            const symbol: []const u8, const st = if (!job.enabled) .{ "⊘", self.meta_style } else switch (job.last) {
                .never => .{ "○", self.meta_style },
                .ok => .{ "✓", self.ok_style },
                .failed => .{ "✗", self.failed_style },
                .running => .{ "◐", self.running_style },
            };
            const own = if (job.enabled) base else self.meta_style.over(base);
            var rest = rows.skip(rows.left(row.rect, symbol, st.over(base), buf), 1);
            rest = rows.column(rest, job.name, names, own, buf);
            rest = rows.column(rest, job.schedule, times, self.meta_style.over(base), buf);
            if (width > 0) {
                const strip = rows.first(rest, width);
                buf.fill(strip, "·", self.meta_style.over(base));
                for (job.minutes) |minute| buf.fill(rows.first(rows.skip(strip, @as(u32, minute % day) * width / day), 1), "■", (if (job.enabled) self.run_style else self.meta_style).over(base));
                if (self.now) |now| {
                    const spot = rows.first(rows.skip(strip, @as(u32, now % day) * width / day), 1);
                    buf.restyle(spot, self.now_style.withUnderline());
                }
                rest = rows.skip(rest, width + 1);
            }
            if (self.untilNext(row.index)) |wait| {
                _ = if (wait >= 60) rows.leftFmt(rest, "in {d}h", .{wait / 60}, own, buf) else rows.leftFmt(rest, "in {d}m", .{wait}, own, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the strip of the day and the next run" {
    var list: CronList = .{ .now = 13 * 60, .jobs = &.{
        .{ .name = "wash", .schedule = "6h", .minutes = &.{ 0, 360, 720, 1080 }, .last = .ok },
        .{ .name = "bake", .schedule = "5:30", .minutes = &.{330}, .last = .failed },
        .{ .name = "sing", .enabled = false },
    } };
    try testing.expectEqual(300, list.untilNext(0));
    try testing.expectEqual(990, list.untilNext(1));
    try expectRender(testing.allocator, 34, 4, list,
        \\            00 06 12 18
        \\✓ wash 6h   ■··■··■··■·· in 5h
        \\✗ bake 5:30 ··■········· in 16h
        \\⊘ sing      ············
    );
    _ = list.handleKey(.{ .code = .{ .char = 'r' } }, .init(0, 0, 34, 4));
    try testing.expectEqual(CronList.Request{ .run = 0 }, list.takeRequest().?);
}
