//! `ThroughputChart`: what comes in above a line and what goes out below it,
//! the newest at the right.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ThroughputChart = struct {
    /// Bytes per second, the oldest first.
    received: []const f64 = &.{},
    sent: []const f64 = &.{},
    /// The value at both edges, or null for the highest one shown.
    max: ?f64 = null,
    show_labels: bool = true,
    style: Style = .{},
    received_style: Style = Style.default.withFg(.green),
    sent_style: Style = Style.default.withFg(.blue),
    label_style: Style = Style.default.withDim(),

    fn highest(values: []const f64, count: u16) f64 {
        var top: f64 = 0;
        for (values[values.len -| count..]) |v| {
            if (std.math.isFinite(v)) top = @max(top, v);
        }
        return top;
    }

    fn drawSide(values: []const f64, area: Rect, top: f64, down: bool, style: Style, buf: *Buffer) void {
        const shown = values[values.len -| area.width..];
        const eighths = @as(u32, area.height) * 8;
        for (shown, 0..) |value, i| {
            const part = value / top;
            if (!(part > 0)) continue;
            const n: u32 = @intFromFloat(@ceil(@min(part, 1) * @as(f64, @floatFromInt(eighths))));
            const x = area.right() - @as(u16, @intCast(shown.len - i));
            const lane: Rect = .init(x, area.y, 1, area.height);
            if (down) bars.draw(buf, lane, .up, eighths - n, eighths, style) else bars.draw(buf, lane, .up, 0, n, style);
        }
    }

    pub fn render(self: ThroughputChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const labels: u16 = if (self.show_labels and area.width >= 24) 10 else 0;
        const plot = rows.skip(area, labels);
        const upper: Rect = .init(plot.x, plot.y, plot.width, (plot.height + 1) / 2);
        const lower = rows.below(plot, upper.height);
        const top = self.max orelse @max(highest(self.received, plot.width), highest(self.sent, plot.width));
        if (top > 0) {
            drawSide(self.received, upper, top, false, self.received_style.over(self.style), buf);
            if (!lower.isEmpty()) drawSide(self.sent, lower, top, true, self.sent_style.over(self.style), buf);
        }
        if (labels == 0) return;
        label(rows.rowRect(area, upper.height - 1), "↓", self.received, self.received_style.over(self.style), self.style, buf);
        if (!lower.isEmpty()) label(rows.rowRect(area, upper.height), "↑", self.sent, self.sent_style.over(self.style), self.style, buf);
        if (area.height < 4) return;
        var a: [32]u8 = undefined;
        const edge = format.size(if (top > 0) @intFromFloat(@min(top, 1e18)) else 0, &a);
        _ = rows.number(rows.rowRect(area, 0), edge, 9, self.label_style.over(self.style), buf);
        _ = rows.number(rows.rowRect(area, area.height - 1), edge, 9, self.label_style.over(self.style), buf);
    }

    fn label(row: Rect, arrow: []const u8, values: []const f64, st: Style, base: Style, buf: *Buffer) void {
        const now = if (values.len > 0) values[values.len - 1] else 0;
        var a: [32]u8 = undefined;
        _ = rows.left(row, arrow, st, buf);
        _ = rows.number(rows.skip(row, 1), format.size(if (now > 0) @intFromFloat(@min(now, 1e18)) else 0, &a), 8, base, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "both ways from the middle" {
    const chart: ThroughputChart = .{ .received = &.{ 1, 2, 4 }, .sent = &.{ 4, 0, 2 } };
    try expectRender(testing.allocator, 4, 2, chart,
        \\ ▂▄█
        \\ █ ▄
    );
}
