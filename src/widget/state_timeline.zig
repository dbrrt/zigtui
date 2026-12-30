//! `StateTimeline`: which state something was in, and when, in one lane for
//! each thing.

const std = @import("std");
const Level = @import("badge.zig").Level;
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const StateSpan = struct {
    from: f64,
    to: f64,
    /// Drawn in the span when there is room.
    label: []const u8 = "",
    level: Level = .neutral,
};

pub const StateLane = struct {
    name: []const u8 = "",
    spans: []const StateSpan = &.{},
};

pub const StateTimeline = struct {
    lanes: []const StateLane = &.{},
    from: f64 = 0,
    to: f64 = 1,
    /// Titles spread evenly from the left to the right end.
    ticks: []const []const u8 = &.{},
    style: Style = .{},
    neutral_style: Style = Style.default.withFg(.white),
    label_style: Style = Style.default.withDim(),

    fn cell(self: StateTimeline, value: f64, width: u16) u16 {
        const part = (value - self.from) / (self.to - self.from);
        return if (part > 0) @intFromFloat(@round(@min(part, 1) * @as(f64, @floatFromInt(width)))) else 0;
    }

    pub fn render(self: StateTimeline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.lanes.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.lanes, "name", area.width / 3);
        const foot: u16 = @intFromBool(self.ticks.len > 0 and area.height > 1);
        for (self.lanes, 0..) |lane, i| {
            if (i + foot >= area.height) break;
            const rest = rows.column(rows.rowRect(area, i), lane.name, names, self.style, buf);
            buf.fill(rest, "·", self.label_style.over(self.style));
            for (lane.spans) |span| {
                const x = self.cell(span.from, rest.width);
                const end = self.cell(span.to, rest.width);
                if (end <= x) continue;
                const box = rows.first(rows.skip(rest, x), end - x);
                const st = (if (span.level == .neutral) self.neutral_style else Style.default.withFg(span.level.color())).over(self.style);
                buf.fill(box, "▄", st);
                // The sign tells the state without the color.
                const w = text.width(span.label);
                if (w > 0 and w + 3 <= box.width) {
                    _ = rows.left(rows.left(rows.left(box, span.level.symbol(), st, buf), " ", st, buf), span.label, st, buf);
                } else if (span.level != .neutral) _ = rows.left(box, span.level.symbol(), st, buf);
            }
        }
        if (foot == 0) return;
        const line = rows.skip(rows.rowRect(area, @min(self.lanes.len, area.height - 1)), names + 1);
        for (self.ticks, 0..) |tick, i| {
            const w = text.width(tick);
            if (w > line.width) continue;
            const x = if (self.ticks.len > 1) @as(usize, line.width - w) * i / (self.ticks.len - 1) else 0;
            _ = rows.left(rows.skip(line, x), tick, self.label_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "spans with and without room for a label" {
    const chart: StateTimeline = .{ .to = 10, .ticks = &.{ "0", "10" }, .lanes = &.{
        .{ .name = "oven", .spans = &.{ .{ .from = 0, .to = 6, .label = "hot", .level = .success }, .{ .from = 6, .to = 8, .label = "cold", .level = .danger } } },
        .{ .name = "bar" },
    } };
    try expectRender(testing.allocator, 15, 3, chart,
        \\oven ✓ hot▄✗▄··
        \\bar  ··········
        \\     0       10
    );
}
