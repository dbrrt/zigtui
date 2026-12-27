//! `CoreMeters`: many small meters in columns, one for each core or disk.

const gauge = @import("gauge.zig");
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

pub const CoreMeters = struct {
    /// Each in [0, 1].
    values: []const f32,
    /// Defaults to numbers from 0.
    labels: []const []const u8 = &.{},
    /// 0 for as many as fit.
    columns: u16 = 0,
    min_width: u16 = 18,
    symbol: []const u8 = "|",
    thresholds: []const gauge.Threshold = &.{
        .{ .from = 0, .style = Style.default.withFg(.green) },
        .{ .from = 0.6, .style = Style.default.withFg(.yellow) },
        .{ .from = 0.85, .style = Style.default.withFg(.red) },
    },
    label_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withBold(),
    value_style: Style = Style.default.withDim(),

    fn columnCount(self: *const CoreMeters, width: u16) u16 {
        const n = if (self.columns > 0) self.columns else @max(width / @max(self.min_width, 1), 1);
        return @intCast(@min(n, @max(self.values.len, 1)));
    }

    /// Rows needed at this width.
    pub fn height(self: *const CoreMeters, width: u16) u16 {
        const n = self.columnCount(width);
        return std.math.lossyCast(u16, (self.values.len + n - 1) / n);
    }

    pub fn render(self: CoreMeters, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.values.len == 0) return;
        const columns = self.columnCount(area.width);
        const rows = self.height(area.width);
        var digits: [8]u8 = undefined;
        const last = std.fmt.bufPrint(&digits, "{d}", .{self.values.len - 1}) catch &digits;
        var widest: u16 = @intCast(last.len);
        if (self.labels.len > 0) {
            widest = 0;
            for (self.labels) |label| widest = @max(widest, text.width(label));
        }
        for (self.values, 0..) |value, i| {
            const column: u32 = @intCast(i / rows);
            const row: u16 = @intCast(i % rows);
            if (row >= area.height) continue;
            const x0: u16 = @intCast(area.width * column / columns);
            const x1: u16 = @intCast(area.width * (column + 1) / columns);
            // A blank column between the meters.
            const cell: Rect = .init(area.x + x0, area.y + row, x1 - x0 - @intFromBool(column + 1 < columns and x1 > x0), 1);
            var scratch: [24]u8 = undefined;
            const label = if (self.labels.len == 0) std.fmt.bufPrint(&scratch, "{d}", .{i}) catch "" else if (i < self.labels.len) self.labels[i] else "";
            self.renderMeter(label, @min(widest, cell.width), gauge.clamp(value), cell, buf);
        }
    }

    fn renderMeter(self: CoreMeters, label: []const u8, label_width: u16, value: f32, cell: Rect, buf: *Buffer) void {
        (Content{ .text = label }).draw(.init(cell.x, cell.y, label_width, 1), buf, self.label_style, .right, "");
        const bar: Rect = .init(cell.x + label_width, cell.y, cell.width - label_width, 1);
        if (bar.width < 3) return;
        _ = buf.setCell(bar.x, bar.y, "[", self.border_style);
        _ = buf.setCell(bar.right() - 1, bar.y, "]", self.border_style);
        const inside: Rect = .init(bar.x + 1, bar.y, bar.width - 2, 1);
        const lit: u16 = @intFromFloat(@round(value * @as(f32, @floatFromInt(inside.width))));
        const st = gauge.levelStyle(self.thresholds, value) orelse self.value_style;
        buf.fill(.init(inside.x, inside.y, lit, 1), self.symbol, st);
        var scratch: [8]u8 = undefined;
        const shown = std.fmt.bufPrint(&scratch, "{d:.0}%", .{value * 100}) catch unreachable;
        if (shown.len > inside.width) return;
        const at: u16 = inside.right() - @as(u16, @intCast(shown.len));
        _ = buf.setString(at, inside.y, shown, inside.width, if (inside.x + lit > at) st else self.value_style);
    }
};

test "meters fill columns from the top" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var meters: CoreMeters = .{ .values = &.{ 0.5, 1, 0, std.math.nan(f32) }, .columns = 2 };
    try expectRender(testing.allocator, 28, 2, meters,
        \\0[|||||  50%] 2[         0%]
        \\1[||||||100%] 3[         0%]
    );
    meters.columns = 0;
    try testing.expectEqual(4, meters.height(20));
    try testing.expectEqual(1, meters.height(90));
    meters.labels = &.{ "sda", "sdb" };
    for (0..9) |w| for (0..4) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        meters.render(buf.area, &buf);
        meters.columns = @intCast(w % 4);
    };
}
