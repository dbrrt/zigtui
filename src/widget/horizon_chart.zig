//! `HorizonChart`: many series in one row each. A value that does not fit in
//! the row starts again from the bottom in a stronger color.

const std = @import("std");
const bars = @import("../bars.zig");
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

pub const HorizonSeries = struct {
    name: []const u8 = "",
    /// The oldest first.
    values: []const f64 = &.{},
};

pub const HorizonChart = struct {
    series: []const HorizonSeries = &.{},
    /// The value of a cell that is full in the strongest color, or null for
    /// the highest one of each series.
    max: ?f64 = null,
    /// From the weakest to the strongest.
    band_styles: []const Style = &.{ Style.default.withFg(.blue), Style.default.withFg(.cyan), Style.default.withFg(.yellow), Style.default.withFg(.red) },
    show_values: bool = true,
    offset: usize = 0,
    focused: bool = false,
    style: Style = .{},
    label_style: Style = .{},

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *HorizonChart, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const move = rows.Viewport.Move.fromKey(key) orelse return false;
        const v = rows.viewport(self, self.series.len, area.height);
        if (v.maxOffset() == 0) return false;
        self.offset = v.scrolled(move);
        return true;
    }

    /// The wheel scrolls.
    pub fn handleMouse(self: *HorizonChart, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const v = rows.viewport(self, self.series.len, area.height);
        self.offset = event.scrolled(v.offset, v.maxOffset()) orelse return false;
        return true;
    }

    pub fn render(self: HorizonChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.series.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.series, "name", area.width / 3);
        const numbers: u16 = if (self.show_values and area.width >= 24) 6 else 0;
        var it = rows.visible(self, self.series.len, area);
        while (it.next()) |row| {
            const series = self.series[row.index];
            const rest = if (names > 0) rows.column(row.rect, series.name, names, self.label_style.over(self.style), buf) else row.rect;
            const lane = rows.first(rest, rest.width -| numbers);
            const shown = series.values[series.values.len -| lane.width..];
            var top: f64 = 0;
            for (shown) |v| {
                if (std.math.isFinite(v)) top = @max(top, v);
            }
            const max = self.max orelse top;
            for (shown, 0..) |value, i| self.drawCell(rows.first(rows.skip(lane, lane.width - shown.len + i), 1), value / max, buf);
            if (numbers == 0 or series.values.len == 0) continue;
            var a: [32]u8 = undefined;
            _ = rows.right(rest, format.compact(series.values[series.values.len - 1], &a), 0, self.label_style.over(self.style), buf);
        }
    }

    fn drawCell(self: HorizonChart, cell: Rect, part: f64, buf: *Buffer) void {
        const bands = self.band_styles.len;
        if (!(part > 0) or bands == 0) return;
        const steps: u32 = @intCast(@min(bands, 64) * 8);
        const n: u32 = @intFromFloat(@ceil(@min(part, 1) * @as(f64, @floatFromInt(steps))));
        const band = (n - 1) / 8;
        // What is left of the cell shows the band below.
        const st = self.band_styles[band].over(self.style);
        const behind = if (band > 0) st.withBg(self.band_styles[band - 1].fg) else st;
        bars.draw(buf, cell, .up, 0, n - band * 8, behind);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "values start again in the next band" {
    const chart: HorizonChart = .{ .show_values = false, .series = &.{.{ .name = "a", .values = &.{ 1, 8, 9, 32 } }} };
    try expectRender(testing.allocator, 6, 1, chart, "a ▁█▁█");
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 6, 1));
    defer buf.deinit();
    chart.render(buf.area, &buf);
    try testing.expect(buf.getCell(4, 0).style.fg.eql(.cyan));
    try testing.expect(buf.getCell(4, 0).style.bg.eql(.blue));
}
