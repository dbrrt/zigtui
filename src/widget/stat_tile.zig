//! `StatTile`: one number with its name, its change, and its history.

const BigText = @import("big_text.zig").BigText;
const Sparkline = @import("sparkline.zig").Sparkline;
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

pub const StatTile = struct {
    label: []const u8,
    /// Already written out, see `format.compact`.
    value: []const u8,
    /// In percent.
    change: ?f64 = null,
    /// Whether a rise is good news, bad news, or neither.
    rising_is: enum { good, bad, neutral } = .good,
    /// Earlier values, drawn at the bottom when there is room.
    history: []const f64 = &.{},
    /// Write the value in large letters, where they fit.
    big: bool = false,
    style: Style = Style.default.withBold(),
    label_style: Style = Style.default.withDim(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),
    bar_style: Style = Style.default.withFg(.blue),

    pub fn render(self: StatTile, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        (Content{ .text = self.label }).draw(.init(area.x, area.y, area.width, 1), buf, self.label_style, .left, "…");
        if (area.height == 1) return;

        const large: BigText = .{ .content = self.value, .style = self.style };
        const is_big = self.big and large.width() <= area.width and area.height >= 1 + large.height();
        const value_height = if (is_big) large.height() else 1;
        const y = area.y + 1;
        var x = area.x;
        if (is_big) {
            large.render(.init(x, y, area.width, value_height), buf);
            x += large.width();
        } else x = buf.setString(x, y, self.value, area.width, self.style);
        self.renderChange(.init(x, y + value_height - 1, area.right() - x, 1), buf);

        const used = 1 + value_height;
        if (self.history.len == 0 or area.height <= used) return;
        const w = std.math.lossyCast(u16, @min(self.history.len, area.width));
        (Sparkline{ .values = self.history[self.history.len - w ..], .style = self.bar_style })
            .render(.init(area.x, area.y + used, area.width, area.height - used), buf);
    }

    fn renderChange(self: StatTile, area: Rect, buf: *Buffer) void {
        const change = self.change orelse return;
        if (std.math.isNan(change)) return;
        var scratch: [40]u8 = undefined;
        const size = @min(@abs(change), 999_999);
        // What rounds to nothing has no direction.
        const flat = size < 0.05;
        const bad = !flat and self.rising_is != .neutral and (change > 0) != (self.rising_is == .good);
        // The mark says without color what the color says.
        const shown = std.fmt.bufPrint(&scratch, " {s}{d:.1}%{s}", .{ if (flat) "=" else if (change > 0) "▲" else "▼", size, if (bad) "!" else "" }) catch unreachable;
        if (text.width(shown) > area.width) return;
        const st = if (flat or self.rising_is == .neutral) self.label_style else if (bad) self.error_style else self.success_style;
        _ = buf.setString(area.x, area.y, shown, area.width, st);
    }
};

test "a tile with its change and history" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var tile: StatTile = .{ .label = "Orders", .value = "142", .change = -3.14, .history = &.{ 0, 4, 8 } };
    try expectRender(testing.allocator, 14, 3, tile, "Orders\n142 ▼3.1%!\n ▄█");
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 14, 2));
    defer buf.deinit();
    tile.render(buf.area, &buf);
    try testing.expectEqual(tile.error_style, buf.getCell(5, 1).style);
    tile.big = true;
    tile.value = "7";
    tile.change = 0.01;
    try expectRender(testing.allocator, 14, 4, tile, "Orders\n▀▀█\n  █\n  ▀ =0.0%");
    for (0..9) |w| for (0..6) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        tile.change = std.math.inf(f64);
        tile.render(small.area, &small);
    };
}
