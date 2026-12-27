//! `LineGauge`: single-row progress, thinner than `Gauge`.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const gauge = @import("gauge.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const LineGauge = struct {
    /// Progress in [0, 1]; values outside are clamped.
    ratio: f32,
    /// Rendered before the line, followed by a space.
    label: []const u8 = "",
    filled_symbol: []const u8 = "━",
    unfilled_symbol: []const u8 = "─",
    style: Style = .{},
    filled_style: Style = .{},
    unfilled_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    /// Append a percentage after the line.
    show_percentage: bool = false,
    /// Styles for the filled part from a ratio on, in rising order.
    thresholds: []const gauge.Threshold = &.{},
    /// See `Gauge.indeterminate`.
    indeterminate: ?usize = null,

    pub fn render(self: LineGauge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const y = area.y;
        const clamped = gauge.clamp(self.ratio);
        const filled_style = gauge.levelStyle(self.thresholds, clamped) orelse self.filled_style;

        var x = area.x;
        if (self.label.len > 0) {
            const shown = text.truncate(self.label, area.width / 2);
            x = buf.setString(x, y, shown, area.width, self.label_style);
            if (x < area.right()) x = buf.setString(x, y, " ", 1, self.style);
        }

        var right = area.right();
        var pct_buf: [8]u8 = undefined;
        var pct: []const u8 = "";
        if (self.show_percentage and self.indeterminate == null) {
            pct = std.fmt.bufPrint(&pct_buf, " {d}%", .{
                @as(u32, @intFromFloat(@round(clamped * 100))),
            }) catch "";
            // Without room for it, the line matters more.
            if (text.width(pct) >= right -| x) pct = "";
            right -= @intCast(text.width(pct));
        }

        const span = right -| x;
        if (span > 0) {
            const range: [2]u16 = if (self.indeterminate) |step|
                gauge.bounce(step, span, buf.reduced_motion)
            else
                .{ 0, @intFromFloat(@round(@as(f32, @floatFromInt(span)) * clamped)) };
            var i: u16 = 0;
            while (i < span) : (i += 1) {
                const is_filled = i >= range[0] and i < range[1];
                _ = buf.setCell(
                    x + i,
                    y,
                    if (is_filled) self.filled_symbol else self.unfilled_symbol,
                    if (is_filled) filled_style else self.unfilled_style,
                );
            }
        }

        if (pct.len > 0) _ = buf.setString(right, y, pct, area.right() -| right, self.style);
    }
};

const testing = std.testing;

test "line gauge fills proportionally" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (LineGauge{ .ratio = 0.5 }).render(buf.area, &buf);

    try testing.expectEqualStrings("━", buf.getCell(4, 0).bytes());
    try testing.expectEqualStrings("─", buf.getCell(5, 0).bytes());
}

test "a label shifts the line right" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (LineGauge{ .ratio = 1.0, .label = "cpu" }).render(buf.area, &buf);

    try testing.expectEqualStrings("c", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(3, 0).bytes());
    try testing.expectEqualStrings("━", buf.getCell(4, 0).bytes());
    try testing.expectEqualStrings("━", buf.getCell(9, 0).bytes());
}

test "percentage is appended at the right" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 1));
    defer buf.deinit();

    (LineGauge{ .ratio = 0.5, .show_percentage = true }).render(buf.area, &buf);

    try testing.expectEqualStrings("5", buf.getCell(9, 0).bytes());
    try testing.expectEqualStrings("0", buf.getCell(10, 0).bytes());
    try testing.expectEqualStrings("%", buf.getCell(11, 0).bytes());
}

test "out-of-range ratios are clamped" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();

    (LineGauge{ .ratio = 9.0 }).render(buf.area, &buf);
    try testing.expectEqualStrings("━", buf.getCell(3, 0).bytes());

    buf.reset();
    (LineGauge{ .ratio = -9.0 }).render(buf.area, &buf);
    try testing.expectEqualStrings("─", buf.getCell(0, 0).bytes());
}
