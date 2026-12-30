//! `StopwatchLap`: lap and split timer table highlighting fastest and slowest
//! laps with pace deltas against the average lap.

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

pub const StopwatchAction = enum { toggle, lap, reset };

pub const LapEntry = struct {
    number: u32,
    lap_ms: u64,
    label: []const u8 = "",
};

pub const StopwatchLap = struct {
    laps: []const LapEntry = &.{},
    elapsed_ms: u64 = 0,
    running: bool = false,
    show_header: bool = true,
    show_deltas: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?StopwatchAction = null,
    empty_text: []const u8 = "No laps recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fast_success_style: Style = Style.default.withFg(.green).withBold(),
    slow_danger_style: Style = Style.default.withFg(.red).withBold(),
    running_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Pending timer action (`toggle`, `lap`, `reset`), once.
    pub fn takeRequest(self: *StopwatchLap) ?StopwatchAction {
        return rows.take(&self.request);
    }

    fn bodyArea(self: StopwatchLap, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// Space/Enter toggles start/pause; `l` records a lap; `r` resets.
    pub fn handleKey(self: *StopwatchLap, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches(' ', .{}) or key.is(.enter)) {
            self.request = .toggle;
            return true;
        }
        if (key.matches('l', .{})) {
            self.request = .lap;
            return true;
        }
        if (key.matches('r', .{})) {
            self.request = .reset;
            return true;
        }
        return rows.handleKey(self, key, self.laps.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *StopwatchLap, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (self.show_header and area.height > 1 and event.isLeft(.press) and event.row == area.y) {
            self.request = .toggle;
            return true;
        }
        return rows.handleMouse(self, event, self.bodyArea(area), self.laps.len) != .none;
    }

    pub fn render(self: StopwatchLap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var total_laps_ms: u64 = 0;
        var fastest_idx: usize = 0;
        var slowest_idx: usize = 0;
        for (self.laps, 0..) |lap, i| {
            const clamped = @min(lap.lap_ms, 1_000_000_000_000);
            total_laps_ms +|= clamped;
            if (clamped < @min(self.laps[fastest_idx].lap_ms, 1_000_000_000_000)) fastest_idx = i;
            if (clamped > @min(self.laps[slowest_idx].lap_ms, 1_000_000_000_000)) slowest_idx = i;
        }
        const avg_ms: u64 = if (self.laps.len > 0) total_laps_ms / self.laps.len else 0;
        const shown_total = @max(@min(self.elapsed_ms, 1_000_000_000_000), total_laps_ms);

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            var t_buf: [32]u8 = undefined;
            const state_lbl: []const u8 = if (self.running) "● RUN" else "■ HOLD";
            const state_st = if (self.running) self.running_accent_style.over(self.style) else meta;
            hdr = rows.rightFmt(hdr, 8, "{d} laps", .{self.laps.len}, meta, buf);
            hdr = rows.left(hdr, state_lbl, state_st, buf);
            hdr = rows.skip(hdr, 2);
            rows.cut(hdr, format.duration(shown_total, &t_buf), self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.laps.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, self.laps.len, body);
        while (it.next()) |row| {
            const lap = self.laps[row.index];
            const current = row.index == @min(self.selected, self.laps.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            var split_ms: u64 = 0;
            for (self.laps[0 .. row.index + 1]) |prev| {
                split_ms +|= @min(prev.lap_ms, 1_000_000_000_000);
            }
            const cur_ms = @min(lap.lap_ms, 1_000_000_000_000);
            const is_fast = self.laps.len > 1 and row.index == fastest_idx and fastest_idx != slowest_idx;
            const is_slow = self.laps.len > 1 and row.index == slowest_idx and fastest_idx != slowest_idx;

            var num_buf: [16]u8 = undefined;
            const num_str = std.fmt.bufPrint(&num_buf, "#{d}", .{lap.number}) catch "#0";
            var rest = rows.column(row.rect, num_str, 4, row_meta, buf);

            var lap_buf: [32]u8 = undefined;
            const lap_st = if (is_fast)
                self.fast_success_style.over(base)
            else if (is_slow)
                self.slow_danger_style.over(base)
            else
                base;
            rest = rows.column(rest, format.duration(cur_ms, &lap_buf), 8, lap_st, buf);

            var split_buf: [32]u8 = undefined;
            rest = rows.column(rest, format.duration(split_ms, &split_buf), 8, row_meta, buf);

            if (is_fast) {
                rest = rows.right(rest, "FAST", 4, self.fast_success_style.over(base), buf);
            } else if (is_slow) {
                rest = rows.right(rest, "SLOW", 4, self.slow_danger_style.over(base), buf);
            }

            if (self.show_deltas) {
                var d_buf: [32]u8 = undefined;
                if (cur_ms >= avg_ms) {
                    const diff_str = format.duration(cur_ms - avg_ms, &d_buf);
                    rest = rows.rightFmt(rest, 4, "+{s}", .{diff_str}, row_meta, buf);
                } else {
                    const diff_str = format.duration(avg_ms - cur_ms, &d_buf);
                    rest = rows.rightFmt(rest, 4, "-{s}", .{diff_str}, row_meta, buf);
                }
            }
            rows.cut(rest, lap.label, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stopwatch lap renders lap durations, cumulative splits and fast/slow tags" {
    var sw: StopwatchLap = .{
        .running = true,
        .elapsed_ms = 270_000,
        .laps = &.{
            .{ .number = 1, .lap_ms = 80_000, .label = "dough" },
            .{ .number = 2, .lap_ms = 70_000, .label = "sauce" },
            .{ .number = 3, .lap_ms = 120_000, .label = "bake" },
        },
    };
    try expectRender(
        testing.allocator,
        42,
        4,
        sw,
        \\● RUN  4m 30s                       3 laps
        \\#1   1m 20s   1m 20s   dough          -10s
        \\#2   1m 10s   2m 30s   sauce     -20s FAST
        \\#3   2m 00s   4m 30s   bake      +30s SLOW
        ,
    );
    const area: Rect = .init(0, 0, 42, 4);
    try testing.expect(sw.handleKey(.{ .code = .{ .char = 'l' } }, area));
    try testing.expectEqual(StopwatchAction.lap, sw.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, sw, "");
    try expectRender(testing.allocator, 1, 1, StopwatchLap{}, "N");
}
