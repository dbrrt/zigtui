//! `CohortTable`: how many of those who started together are still there after
//! each period, the darker the more.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Cohort = struct {
    label: []const u8 = "",
    size: f64 = 0,
    /// The part that is left after each period, from 0 to 1.
    kept: []const f64 = &.{},
};

pub const CohortTable = struct {
    cohorts: []const Cohort = &.{},
    /// Titles of the periods.
    periods: []const []const u8 = &.{},
    offset: usize = 0,
    focused: bool = false,
    style: Style = .{},
    title_style: Style = Style.default.withDim(),
    /// The background of a cell at 1. Lower ones are nearer to black.
    color: Color = .{ .rgb = .{ .r = 40, .g = 130, .b = 220 } },

    fn list(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *CohortTable, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const move = rows.Viewport.Move.fromKey(key) orelse return false;
        const v = rows.viewport(self, self.cohorts.len, list(area).height);
        if (v.maxOffset() == 0) return false;
        self.offset = v.scrolled(move);
        return true;
    }

    /// The wheel scrolls.
    pub fn handleMouse(self: *CohortTable, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const v = rows.viewport(self, self.cohorts.len, list(area).height);
        self.offset = event.scrolled(v.offset, v.maxOffset()) orelse return false;
        return true;
    }

    fn shade(self: CohortTable, part: f64) Style {
        const full = self.color.toRgb() orelse return self.style;
        const k = 0.25 + 0.75 * part;
        const mix = struct {
            fn of(c: u8, by: f64) u8 {
                return @intFromFloat(@as(f64, @floatFromInt(c)) * by);
            }
        }.of;
        return self.style.withBg(Color.rgbOf(mix(full.r, k), mix(full.g, k), mix(full.b, k))).withFg(.bright_white);
    }

    pub fn render(self: CohortTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.cohorts.len == 0) return;
        buf.fill(area, " ", self.style);
        const inside = list(area);
        const names = rows.widest(self.cohorts, "label", area.width / 3);
        const title = self.title_style.over(self.style);
        if (inside.height < area.height) {
            var head = rows.number(rows.skip(rows.rowRect(area, 0), names + 1), "size", 5, title, buf);
            for (self.periods) |period| head = rows.number(head, period, 4, title, buf);
        }
        var it = rows.visible(self, self.cohorts.len, inside);
        while (it.next()) |row| {
            const cohort = self.cohorts[row.index];
            var a: [32]u8 = undefined;
            var rest = rows.column(row.rect, cohort.label, names, self.style, buf);
            rest = rows.number(rest, format.compact(cohort.size, &a), 5, title, buf);
            for (cohort.kept) |kept| {
                if (rest.width < 5) break;
                const part = if (kept > 0) @min(kept, 1) else 0;
                const cell = rows.first(rest, 5);
                const st = self.shade(part);
                buf.fill(cell, " ", st);
                _ = rows.number(cell, std.fmt.bufPrint(&a, "{d:.0}%", .{part * 100}) catch "", 4, st, buf);
                rest = rows.skip(rest, 5);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "parts that are left" {
    const table: CohortTable = .{ .periods = &.{ "w1", "w2" }, .cohorts = &.{
        .{ .label = "may", .size = 1200, .kept = &.{ 1, 0.5 } },
        .{ .label = "june", .size = 80, .kept = &.{0.9} },
    } };
    try expectRender(testing.allocator, 21, 3, table,
        \\      size   w1   w2
        \\may   1.2k 100%  50%
        \\june    80  90%
    );
}
