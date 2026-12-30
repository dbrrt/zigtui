//! `DumbbellChart`: two values for each thing and the distance between them,
//! on one scale.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Dumbbell = struct {
    label: []const u8 = "",
    a: f64 = 0,
    b: f64 = 0,
};

pub const DumbbellChart = struct {
    items: []const Dumbbell = &.{},
    /// What the two values are.
    a_name: []const u8 = "",
    b_name: []const u8 = "",
    style: Style = .{},
    a_style: Style = Style.default.withFg(.blue),
    b_style: Style = Style.default.withFg(.yellow),
    line_style: Style = Style.default.withDim(),

    pub fn render(self: DumbbellChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.items.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.items, "label", area.width / 3);
        const foot: u16 = @intFromBool(area.height > 1 and self.a_name.len + self.b_name.len > 0);
        var low = std.math.inf(f64);
        var high = -std.math.inf(f64);
        for (self.items) |item| for ([_]f64{ item.a, item.b }) |v| {
            if (!std.math.isFinite(v)) continue;
            low = @min(low, v);
            high = @max(high, v);
        };
        const numbers: u16 = if (area.width >= names + 26) 6 else 0;
        for (self.items, 0..) |item, i| {
            if (i + foot >= area.height) break;
            const rest = rows.column(rows.rowRect(area, i), item.label, names, self.style, buf);
            const lane = rows.first(rows.skip(rest, numbers), rest.width -| numbers * 2);
            if (lane.isEmpty() or !std.math.isFinite(item.a) or !std.math.isFinite(item.b)) continue;
            const x = cell(item.a, low, high, lane.width);
            const y = cell(item.b, low, high, lane.width);
            const from = @min(x, y);
            buf.fill(rows.first(rows.skip(lane, from), @max(x, y) - from + 1), "─", self.line_style.over(self.style));
            _ = rows.left(rows.skip(lane, x), "○", self.a_style.over(self.style), buf);
            _ = rows.left(rows.skip(lane, y), if (x == y) "◉" else "●", self.b_style.over(self.style), buf);
            if (numbers == 0) continue;
            var s: [32]u8 = undefined;
            const left_first = item.a <= item.b;
            const st = [_]Style{ self.a_style.over(self.style), self.b_style.over(self.style) };
            _ = rows.number(rows.first(rest, numbers), format.compact(@min(item.a, item.b), &s), numbers - 1, st[@intFromBool(!left_first)], buf);
            _ = rows.left(rows.skip(rest, rest.width - numbers + 1), format.compact(@max(item.a, item.b), &s), st[@intFromBool(left_first)], buf);
        }
        if (foot == 0) return;
        const line = rows.skip(rows.rowRect(area, @min(self.items.len, area.height - 1)), names + 1 + numbers);
        var rest = rows.skip(rows.left(line, "○", self.a_style.over(self.style), buf), 1);
        rest = rows.skip(rows.left(rest, self.a_name, self.style, buf), 2);
        rest = rows.skip(rows.left(rest, "●", self.b_style.over(self.style), buf), 1);
        rows.cut(rest, self.b_name, self.style, buf);
    }

    fn cell(value: f64, low: f64, high: f64, width: u16) u16 {
        const part = (value - low) / (high - low);
        return if (part > 0) @intFromFloat(@round(@min(part, 1) * @as(f64, @floatFromInt(width - 1)))) else 0;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "both values on one scale" {
    const chart: DumbbellChart = .{ .a_name = "old", .b_name = "new", .items = &.{
        .{ .label = "tea", .a = 0, .b = 9 },
        .{ .label = "ice", .a = 6, .b = 3 },
        .{ .label = "jam", .a = 5, .b = 5 },
    } };
    try expectRender(testing.allocator, 18, 4, chart,
        \\tea ○────────────●
        \\ice     ●────○
        \\jam        ◉
        \\    ○ old  ● new
    );
}
