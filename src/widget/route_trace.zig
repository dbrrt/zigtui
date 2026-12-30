//! `RouteTrace`: the way to a host, hop by hop, with the range of the times
//! and the packets that got lost.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Hop = struct {
    /// Empty when it did not answer.
    host: []const u8 = "",
    /// Round trips in milliseconds.
    best: f64 = 0,
    mean: f64 = 0,
    worst: f64 = 0,
    /// The part that got lost, 0 to 1.
    loss: f64 = 0,
};

pub const RouteTrace = struct {
    hops: []const Hop = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    range_style: Style = Style.default.withFg(.blue),
    mean_style: Style = Style.default.withFg(.green),
    loss_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *RouteTrace, key: Key, area: Rect) bool {
        return self.focused and rows.handleKey(self, key, self.hops.len, area.height);
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *RouteTrace, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.hops.len) != .none;
    }

    fn cell(value: f64, max: f64, width: u16) u16 {
        const part = value / max;
        const last: f64 = @floatFromInt(width - 1);
        return if (part > 0) @intFromFloat(@round(@min(part, 1) * last)) else 0;
    }

    pub fn render(self: RouteTrace, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.hops.len == 0) return;
        buf.fill(area, " ", self.style);
        var max: f64 = 0;
        for (self.hops) |hop| max = @max(max, hop.worst);
        const hosts = @max(rows.widest(self.hops, "host", area.width / 3), @min(9, area.width / 3));
        var it = rows.visible(self, self.hops.len, area);
        while (it.next()) |row| {
            const hop = self.hops[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.hops.len - 1), buf);
            const meta = self.meta_style.over(base);
            var a: [32]u8 = undefined;
            var rest = rows.number(row.rect, std.fmt.bufPrint(&a, "{d}", .{row.index + 1}) catch "", 2, meta, buf);
            if (hop.host.len == 0) {
                rows.cut(rest, "no answer", meta, buf);
                continue;
            }
            rest = rows.column(rest, hop.host, hosts, base, buf);
            const mean = std.fmt.bufPrint(&a, "{d:.1}ms", .{if (hop.mean > 0) @min(hop.mean, 1e6) else 0}) catch "";
            rest = rows.number(rest, mean, 8, base, buf);
            if (hop.loss > 0) _ = rows.rightFmt(rest, 0, "{d:.0}% lost", .{@min(hop.loss, 1) * 100}, self.loss_style.over(base), buf);
            rest = rows.first(rest, rest.width -| 10);
            if (rest.width < 4) continue;
            const x = cell(hop.best, max, rest.width);
            const end = @max(cell(hop.worst, max, rest.width), x);
            buf.fill(rows.first(rows.skip(rest, x), end - x + 1), "─", self.range_style.over(base));
            buf.fill(rows.first(rows.skip(rest, std.math.clamp(cell(hop.mean, max, rest.width), x, end)), 1), "●", self.mean_style.over(base));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the range of the times, loss and silence" {
    const trace: RouteTrace = .{ .hops = &.{
        .{ .host = "door", .best = 0, .mean = 1, .worst = 2 },
        .{},
        .{ .host = "far.away", .best = 5, .mean = 8, .worst = 10, .loss = 0.25 },
    } };
    try expectRender(testing.allocator, 42, 3, trace,
        \\ 1 door         1.0ms ─●─
        \\ 2 no answer
        \\ 3 far.away     8.0ms      ──●──  25% lost
    );
}
