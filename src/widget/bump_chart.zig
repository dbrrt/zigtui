//! `BumpChart`: how places in a ranking change from one round to the next.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Key = event_mod.Key;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const BumpLine = struct {
    label: []const u8 = "",
    /// The place in each round, from 1 on. 0 when it was not in the ranking.
    places: []const u16 = &.{},
    color: Color = .blue,
};

pub const BumpChart = struct {
    lines: []const BumpLine = &.{},
    /// Titles of the rounds.
    rounds: []const []const u8 = &.{},
    /// The others are dim. The up and down keys go through the last places.
    selected: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    other_style: Style = Style.default.withDim(),

    fn last(self: BumpChart, i: usize) u16 {
        const places = self.lines[i].places;
        return if (places.len > 0) places[places.len - 1] else 0;
    }

    /// The up and down keys select the next line in the last round, and
    /// Escape selects none.
    pub fn handleKey(self: *BumpChart, key: Key) bool {
        if (!self.focused or self.lines.len == 0) return false;
        if (key.is(.escape) and self.selected != null) {
            self.selected = null;
            return true;
        }
        if (!key.is(.up) and !key.is(.down)) return false;
        const from: u16 = if (self.selected) |i| self.last(@min(i, self.lines.len - 1)) else 0;
        var best: ?usize = null;
        for (0..self.lines.len) |i| {
            const place = self.last(i);
            if (place == 0) continue;
            const ahead = from == 0 or (if (key.is(.down)) place > from else place < from);
            if (!ahead) continue;
            const down = key.is(.down) or from == 0;
            if (best == null or (if (down) place < self.last(best.?) else place > self.last(best.?))) best = i;
        }
        self.selected = best orelse return false;
        return true;
    }

    pub fn render(self: BumpChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.lines.len == 0) return;
        buf.fill(area, " ", self.style);
        const foot: u16 = @intFromBool(self.rounds.len > 0 and area.height > 1);
        const names = rows.widest(self.lines, "label", area.width / 3) + 3;
        const plot = rows.first(Rect.init(area.x, area.y, area.width, area.height - foot), area.width -| names);
        var count = self.rounds.len;
        for (self.lines) |line| count = @max(count, line.places.len);
        if (count == 0 or plot.isEmpty()) return;
        // The selected one goes last, on top of the others.
        for (self.lines, 0..) |line, i| if (self.selected != i) self.drawLine(line, count, plot, names, self.selected != null, buf);
        if (self.selected) |i| if (i < self.lines.len) self.drawLine(self.lines[i], count, plot, names, false, buf);
        if (foot == 0) return;
        const row = rows.rowRect(area, area.height - 1);
        for (self.rounds, 0..) |round, i| {
            const next = if (i + 1 < count) column(i + 1, count, plot.width) else area.width;
            const x = column(i, count, plot.width);
            rows.cut(rows.first(rows.skip(row, x), (next -| x) -| 1), round, self.other_style.over(self.style), buf);
        }
    }

    fn column(round: usize, count: usize, width: u16) u16 {
        return if (count > 1) @intCast(round * (width - 1) / (count - 1)) else 0;
    }

    fn drawLine(self: BumpChart, line: BumpLine, count: usize, plot: Rect, names: u16, dim: bool, buf: *Buffer) void {
        const st = if (dim) self.other_style.over(self.style) else Style.default.withFg(line.color).over(self.style);
        var before: ?struct { x: u16, y: u16 } = null;
        for (line.places, 0..) |place, round| {
            if (place == 0 or place > plot.height) {
                before = null;
                continue;
            }
            const x = plot.x + column(round, count, plot.width);
            const y = plot.y + place - 1;
            if (before) |from| if (x > from.x + 1) {
                const bend = from.x + (x - from.x) / 2;
                buf.fill(.init(from.x + 1, from.y, bend - from.x, 1), "─", st);
                buf.fill(.init(bend, y, x - bend, 1), "─", st);
                if (from.y != y) {
                    const high = @min(from.y, y);
                    buf.fill(.init(bend, high, 1, @max(from.y, y) - high), "│", st);
                    _ = buf.setString(bend, from.y, if (y > from.y) "╮" else "╯", 1, st);
                    _ = buf.setString(bend, y, if (y > from.y) "╰" else "╭", 1, st);
                }
            };
            _ = buf.setString(x, y, "●", 1, st);
            before = .{ .x = x, .y = y };
            if (round + 1 != count) continue;
            const room: Rect = .init(plot.right(), y, names, 1);
            rows.cut(rows.leftFmt(rows.skip(room, 1), "{d} ", .{place}, st, buf), line.label, st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lines cross when places change" {
    var chart: BumpChart = .{ .rounds = &.{ "mon", "tue" }, .lines = &.{
        .{ .label = "tea", .places = &.{ 1, 2 } },
        .{ .label = "ice", .places = &.{ 2, 1 } },
    } };
    try expectRender(testing.allocator, 15, 3, chart,
        \\●───╭───● 1 ice
        \\●───╯───● 2 tea
        \\mon     tue
    );
    _ = chart.handleKey(.{ .code = .down });
    try testing.expectEqual(1, chart.selected);
    _ = chart.handleKey(.{ .code = .down });
    try testing.expectEqual(0, chart.selected);
    try testing.expect(!chart.handleKey(.{ .code = .down }));
}
