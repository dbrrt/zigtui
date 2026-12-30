//! `SlopeChart`: what changed between two moments, a line for each thing from
//! its old value to its new one.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const SlopeItem = struct {
    label: []const u8 = "",
    before: f64 = 0,
    after: f64 = 0,
};

pub const SlopeChart = struct {
    items: []const SlopeItem = &.{},
    /// Titles of the two sides.
    before: []const u8 = "",
    after: []const u8 = "",
    /// This one is drawn bold.
    highlighted: ?usize = null,
    style: Style = .{},
    up_style: Style = Style.default.withFg(.green),
    down_style: Style = Style.default.withFg(.red),
    same_style: Style = Style.default.withFg(.blue),
    title_style: Style = Style.default.withDim(),

    pub fn render(self: SlopeChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.items.len == 0) return;
        buf.fill(area, " ", self.style);
        const titles = area.height > 2 and self.before.len + self.after.len > 0;
        const plot = rows.below(area, @intFromBool(titles));
        const side = @min(area.width / 3, rows.widest(self.items, "label", 20) + 6);
        if (titles) {
            const head = rows.rowRect(area, 0);
            _ = rows.right(rows.first(head, side), self.before, 0, self.title_style.over(self.style), buf);
            rows.cut(rows.skip(head, area.width - side), self.after, self.title_style.over(self.style), buf);
        }
        var low = std.math.inf(f64);
        var high = -std.math.inf(f64);
        for (self.items) |item| for ([_]f64{ item.before, item.after }) |v| {
            if (!std.math.isFinite(v)) continue;
            low = @min(low, v);
            high = @max(high, v);
        };
        if (low > high) return;
        // The highlighted one goes last, on top of the others.
        for (0..self.items.len + 1) |k| {
            const i = if (k == self.items.len) self.highlighted orelse return else k;
            if (i >= self.items.len or (k < self.items.len and self.highlighted == i)) continue;
            self.drawItem(self.items[i], k == self.items.len, plot, side, low, high, buf);
        }
    }

    fn lineOf(value: f64, low: f64, high: f64, height: u16) u16 {
        const part = (high - value) / (high - low);
        const last: f64 = @floatFromInt(height - 1);
        return if (part > 0) @intFromFloat(@round(@min(part, 1) * last)) else 0;
    }

    fn drawItem(self: SlopeChart, item: SlopeItem, bold: bool, plot: Rect, side: u16, low: f64, high: f64, buf: *Buffer) void {
        if (!std.math.isFinite(item.before) or !std.math.isFinite(item.after)) return;
        var st = (if (item.after > item.before) self.up_style else if (item.after < item.before) self.down_style else self.same_style).over(self.style);
        if (bold) st = st.withBold();
        const a = lineOf(item.before, low, high, plot.height);
        const b = lineOf(item.after, low, high, plot.height);
        var x: [32]u8 = undefined;
        const from = rows.first(rows.rowRect(plot, a), side);
        const label = rows.rightFmt(from, 0, "{s}", .{format.compact(item.before, &x)}, st, buf);
        if (label.width < from.width) _ = rows.right(label, item.label, 0, st, buf);
        const to = rows.skip(rows.rowRect(plot, b), plot.width - side);
        const rest = rows.leftFmt(to, "{s}", .{format.compact(item.after, &x)}, st, buf);
        rows.cut(rows.skip(rest, 1), item.label, st, buf);
        const lane = rows.skip(rows.first(plot, plot.width - side), side);
        if (lane.width < 3) return;
        const inner: Rect = .init(lane.x + 1, lane.y, lane.width - 2, lane.height);
        const down = b > a;
        const span = @max(a, b) - @min(a, b);
        var line = a;
        for (0..inner.width) |i| {
            // The steps are spread evenly over the width.
            const steps: u16 = @intCast((i + 1) * (@as(usize, span) + 1) / (@as(usize, inner.width) + 1));
            const next = if (down) a + steps else a - steps;
            const col = inner.x + @as(u16, @intCast(i));
            if (next == line) {
                _ = buf.setString(col, plot.y + line, "─", 1, st);
                continue;
            }
            _ = buf.setString(col, plot.y + line, if (down) "╮" else "╯", 1, st);
            while (line != next) {
                line = if (down) line + 1 else line - 1;
                _ = buf.setString(col, plot.y + line, if (line != next) "│" else if (down) "╰" else "╭", 1, st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lines from the old to the new values" {
    const chart: SlopeChart = .{ .items = &.{
        .{ .label = "tea", .before = 1, .after = 3 },
        .{ .label = "ice", .before = 2, .after = 1 },
    } };
    try expectRender(testing.allocator, 24, 3, chart,
        \\             ╭─ 3 tea
        \\   ice 2 ───╮╯
        \\   tea 1 ──╯╰── 1 ice
    );
}
