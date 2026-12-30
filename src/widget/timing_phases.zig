//! `TimingPhases`: one request step by step, each phase starting where the one
//! before it ended.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const TimingPhase = struct {
    name: []const u8,
    ms: f64 = 0,
    color: Color = .blue,
};

pub const TimingPhases = struct {
    phases: []const TimingPhase = &.{},
    show_total: bool = true,
    style: Style = .{},
    track_style: Style = Style.default.withDim(),

    /// All phases together.
    pub fn total(self: TimingPhases) f64 {
        var sum: f64 = 0;
        for (self.phases) |phase| sum += length(phase);
        return sum;
    }

    fn length(phase: TimingPhase) f64 {
        return if (phase.ms > 0) @min(phase.ms, 1e12) else 0;
    }

    pub fn render(self: TimingPhases, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.phases.len == 0) return;
        buf.fill(area, " ", self.style);
        const all = self.total();
        const foot: u16 = @intFromBool(self.show_total and area.height > 1);
        const names = @max(rows.widest(self.phases, "name", area.width / 3), 5 * foot);
        const numbers: u16 = 8;
        const lane = area.width -| (names + numbers + 2);
        var before: f64 = 0;
        for (self.phases, 0..) |phase, i| {
            if (i + foot >= area.height) break;
            var rest = rows.column(rows.rowRect(area, i), phase.name, names, self.style, buf);
            const spot = rows.first(rest, lane);
            buf.fill(spot, "·", self.track_style.over(self.style));
            const cells: f64 = @floatFromInt(@as(u32, lane) * 8);
            const from: u32 = if (all > 0) @intFromFloat(@min(before / all, 1) * cells) else 0;
            before += length(phase);
            const to: u32 = if (all > 0) @intFromFloat(@min(before / all, 1) * cells) else 0;
            if (length(phase) > 0) bars.draw(buf, spot, .right, @min(from, @as(u32, lane) * 8 -| 1), @max(to, from + 1), Style.default.withFg(phase.color).over(self.style));
            rest = rows.skip(rest, lane + 1);
            number(rest, phase.ms, self.style, buf);
        }
        if (foot == 0) return;
        const line = rows.rowRect(area, @min(self.phases.len, area.height - 1));
        rows.cut(rows.first(line, names), "total", self.track_style.over(self.style), buf);
        number(rows.skip(line, names + lane + 2), all, self.style.withBold(), buf);
    }

    /// With a decimal when it is short.
    fn number(row: Rect, ms: f64, style: Style, buf: *Buffer) void {
        var a: [32]u8 = undefined;
        const value = if (ms > 0) @min(ms, 1e12) else 0;
        const str = if (value < 9.95) std.fmt.bufPrint(&a, "{d:.1}ms", .{value}) catch "" else format.duration(@intFromFloat(@round(value)), &a);
        _ = rows.number(row, str, 8, style, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "each phase starts where the last one ended" {
    const phases: TimingPhases = .{ .phases = &.{
        .{ .name = "dns", .ms = 5 },
        .{ .name = "wait", .ms = 15 },
    } };
    try testing.expectEqual(20, phases.total());
    try expectRender(testing.allocator, 23, 3, phases,
        \\dns   ██······    5.0ms
        \\wait  ··██████     15ms
        \\total              20ms
    );
}
