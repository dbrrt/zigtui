//! `WaffleChart`: parts of a whole as squares, which are easier to compare
//! than the slices of a pie.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const WaffleSlice = struct {
    label: []const u8 = "",
    value: f64 = 0,
    color: Color = .blue,
    /// Tells the slices apart without colors.
    symbol: []const u8 = "■",
};

pub const WaffleChart = struct {
    slices: []const WaffleSlice = &.{},
    columns: u16 = 10,
    show_legend: bool = true,
    style: Style = .{},
    empty_style: Style = Style.default.withDim(),

    fn valueOf(slice: WaffleSlice) f64 {
        return if (slice.value > 0 and std.math.isFinite(slice.value)) @min(slice.value, 1e300) else 0;
    }

    pub fn render(self: WaffleChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const columns = @min(self.columns, (area.width + 1) / 2);
        if (columns == 0) return;
        var total: f64 = 0;
        for (self.slices) |slice| total += valueOf(slice);
        const squares = @as(u32, columns) * area.height;
        for (0..squares) |i| {
            // From the top down, a column at a time, so that slices are blocks.
            const at = (@as(f64, @floatFromInt(i)) + 0.5) / @as(f64, @floatFromInt(squares));
            const x = area.x + @as(u16, @intCast(i / area.height)) * 2;
            const y = area.y + @as(u16, @intCast(i % area.height));
            var sum: f64 = 0;
            const slice = for (self.slices) |slice| {
                sum += valueOf(slice) / total;
                if (at < sum) break slice;
            } else {
                _ = buf.setString(x, y, "□", 1, self.empty_style.over(self.style));
                continue;
            };
            _ = buf.setString(x, y, slice.symbol, 1, Style.default.withFg(slice.color).over(self.style));
        }
        const legend = rows.skip(area, columns * 2 + 1);
        if (!self.show_legend or legend.width < 8) return;
        for (self.slices, 0..) |slice, i| {
            if (i >= legend.height) return;
            const share = if (total > 0) valueOf(slice) / total else 0;
            var rest = rows.rowRect(legend, i);
            rest = rows.skip(rows.left(rest, slice.symbol, Style.default.withFg(slice.color).over(self.style), buf), 1);
            rest = rows.rightFmt(rest, 1, "{d:.0}%", .{share * 100}, self.style, buf);
            rows.cut(rest, slice.label, self.style, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "squares for each part" {
    const chart: WaffleChart = .{ .columns = 4, .slices = &.{
        .{ .label = "tea", .value = 3 },
        .{ .label = "ice", .value = 1, .symbol = "●" },
    } };
    try expectRender(testing.allocator, 20, 2, chart,
        \\■ ■ ■ ●  ■ tea   75%
        \\■ ■ ■ ●  ● ice   25%
    );
}
