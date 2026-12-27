//! `Gauge`: a horizontal progress bar with an optional centered label.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Gauge = struct {
    /// Progress in [0, 1]; values outside are clamped.
    ratio: f32,
    style: Style = .{},
    filled_style: Style = Style.default.withReverse(),
    label: []const u8 = "",
    /// Character used for the filled portion. The default relies on the
    /// background color; set it to "█" for a solid bar instead.
    filled_symbol: []const u8 = " ",

    pub fn render(self: Gauge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const clamped = std.math.clamp(self.ratio, 0.0, 1.0);
        const filled: u16 = @intFromFloat(@round(@as(f32, @floatFromInt(area.width)) * clamped));
        const y = area.y + area.height / 2;

        var x = area.x;
        while (x < area.right()) : (x += 1) {
            const is_filled = x - area.x < filled;
            const st = if (is_filled) self.filled_style else self.style;
            _ = buf.setCell(x, y, if (is_filled) self.filled_symbol else " ", st);
        }

        if (self.label.len == 0) return;
        const shown = text.truncate(self.label, area.width);
        var lx = area.x + (area.width -| text.width(shown)) / 2;
        var it = text.graphemes(shown);
        while (it.next()) |c| {
            if (c.width == 0) continue;
            if (lx >= area.right()) break;
            // The label keeps whichever style its column sits on, so it
            // stays legible across the fill boundary.
            const st = if (lx - area.x < filled) self.filled_style else self.style;
            lx += buf.setCell(lx, y, c.bytes, st);
        }
    }

    /// Builds a gauge from a count out of a total, guarding divide-by-zero.
    pub fn fromCount(done: usize, total: usize) Gauge {
        if (total == 0) return .{ .ratio = 0 };
        return .{ .ratio = @as(f32, @floatFromInt(done)) / @as(f32, @floatFromInt(total)) };
    }
};

test "gauge fills proportionally" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    const gauge = Gauge{ .ratio = 0.5 };
    gauge.render(buf.area, &buf);

    try std.testing.expect(buf.getCell(4, 0).style.mods.reverse);
    try std.testing.expect(!buf.getCell(5, 0).style.mods.reverse);
}

test "gauge clamps out-of-range ratios" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();

    (Gauge{ .ratio = 5.0 }).render(buf.area, &buf);
    try std.testing.expect(buf.getCell(3, 0).style.mods.reverse);

    buf.reset();
    (Gauge{ .ratio = -1.0 }).render(buf.area, &buf);
    try std.testing.expect(!buf.getCell(0, 0).style.mods.reverse);
}

test "fromCount handles an empty total" {
    try std.testing.expectEqual(@as(f32, 0), Gauge.fromCount(0, 0).ratio);
    try std.testing.expectEqual(@as(f32, 0.5), Gauge.fromCount(1, 2).ratio);
}
