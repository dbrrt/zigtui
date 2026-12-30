//! `LollipopChart`: categories compared along one scale with thin stems ending
//! in a marker dot, plus an optional target line.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Lollipop = struct {
    label: []const u8 = "",
    value: f64 = 0,
    highlight: bool = false,
};

pub const LollipopChart = struct {
    items: []const Lollipop = &.{},
    /// Optional reference value drawn as a vertical rule across all rows.
    target: ?f64 = null,
    style: Style = .{},
    dot_style: Style = Style.default.withFg(.cyan).withBold(),
    highlight_style: Style = Style.default.withFg(.yellow).withBold(),
    stem_style: Style = Style.default.withFg(.blue),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e300) else 0;
    }

    fn cell(v: f64, high: f64, width: u16) u16 {
        if (width <= 1 or !(high > 0)) return 0;
        const part = std.math.clamp(v / high, 0, 1);
        return @intFromFloat(@round(part * @as(f64, @floatFromInt(width - 1))));
    }

    pub fn render(self: LollipopChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.items.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.items, "label", area.width / 3);
        var high: f64 = 0;
        for (self.items) |it| high = @max(high, clean(it.value));
        const goal = if (self.target) |t| (if (std.math.isFinite(t) and t > 0) @min(t, 1e300) else null) else null;
        if (goal) |g| high = @max(high, g);
        if (!(high > 0)) high = 1;

        const stem_st = self.stem_style.over(self.style);
        const track_st = self.track_style.over(self.style);
        const meta_st = self.meta_style.over(self.style);

        const shown = @min(self.items.len, area.height);
        var val_w: u16 = 0;
        for (self.items[0..shown]) |it| {
            var tmp: [32]u8 = undefined;
            const s = format.compact(if (std.math.isFinite(it.value)) it.value else 0, &tmp);
            val_w = @max(val_w, @as(u16, @intCast(s.len)));
        }

        for (self.items[0..shown], 0..) |item, i| {
            var rest = rows.column(rows.rowRect(area, i), item.label, names, self.style, buf);
            const val = clean(item.value);
            var num_buf: [32]u8 = undefined;
            const v_str = format.compact(if (std.math.isFinite(item.value)) item.value else 0, &num_buf);
            const dot_st = (if (item.highlight) self.highlight_style else self.dot_style).over(self.style);
            if (val_w > 0 and rest.width >= 4 +| val_w +| 1) {
                const vx = rest.right() - @as(u16, @intCast(v_str.len));
                _ = buf.setString(vx, rest.y, v_str, @intCast(v_str.len), if (item.highlight) dot_st else meta_st);
                rest.width -= val_w + 1;
            }
            if (rest.isEmpty()) continue;

            buf.fill(rest, "·", track_st);
            const x = cell(val, high, rest.width);
            if (x > 0) buf.fill(rows.first(rest, x), "─", stem_st);
            if (goal) |g| {
                const gx = cell(g, high, rest.width);
                if (gx < x) {
                    _ = rows.left(rows.skip(rest, gx), "┼", track_st, buf);
                } else if (gx > x) {
                    _ = rows.left(rows.skip(rest, gx), "│", track_st, buf);
                }
            }
            _ = rows.left(rows.skip(rest, x), if (item.highlight) "◆" else "●", dot_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lollipop stems, target line and highlighted leader" {
    const chart: LollipopChart = .{
        .target = 50,
        .items = &.{
            .{ .label = "ramen", .value = 100, .highlight = true },
            .{ .label = "gyoza", .value = 50 },
            .{ .label = "mochi", .value = 25 },
        },
    };
    try expectRender(testing.allocator, 28, 3, chart,
        \\ramen ─────────┼───────◆ 100
        \\gyoza ─────────●········  50
        \\mochi ────●····│········  25
    );
    try expectRender(testing.allocator, 0, 0, chart, "");
    try expectRender(testing.allocator, 1, 1, chart, "");
}
