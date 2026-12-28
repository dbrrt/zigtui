//! `Agenda`: what happens when, for one day or several next to each other.

const canvas = @import("canvas.zig");
const Viewport = @import("../viewport.zig").Viewport;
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

pub const AgendaEntry = struct {
    title: []const u8,
    /// Minutes since midnight.
    start: u16,
    end: u16,
    /// Index of the day it is on.
    day: usize = 0,
    /// Without a background it gets a color by its index.
    style: Style = .{},
};

pub const Agenda = struct {
    /// Sorted by start.
    entries: []const AgendaEntry,
    /// One heading per day.
    days: []const []const u8 = &.{""},
    /// Minutes since midnight of the first and the last row.
    from: u16 = 8 * 60,
    to: u16 = 20 * 60,
    row_minutes: u16 = 30,
    /// Draws a line at this time.
    now: ?struct { day: usize, minute: u16 } = null,
    selected: usize = 0,
    /// First visible row.
    offset: usize = 0,
    focused: bool = false,
    header_style: Style = Style.default.withBold(),
    time_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    text_style: Style = Style.default.withFg(.black),
    selected_style: Style = Style.default.withReverse().withBold(),
    now_style: Style = Style.default.withFg(.red),

    /// Entries past this many are not shown.
    pub const max_entries = 128;
    const gutter = 6;

    const Place = struct { lane: u8 = 0, lanes: u8 = 1, top: usize = 0, bottom: usize = 0, shown: bool = false };

    fn rowTotal(self: *const Agenda) usize {
        return (self.to -| self.from + self.row(1) - 1) / self.row(1);
    }

    fn row(self: *const Agenda, n: usize) usize {
        return @max(self.row_minutes, 1) * n;
    }

    /// Finds a lane for each entry, so that those sharing a row are next to
    /// each other.
    fn places(self: *const Agenda, out: *[max_entries]Place) []Place {
        const n = @min(self.entries.len, max_entries);
        for (self.entries[0..n], out[0..n]) |entry, *place| {
            place.* = .{};
            const start = @max(entry.start, self.from);
            const end = @min(entry.end, self.to);
            if (entry.day >= self.days.len or end <= start) continue;
            place.top = (start - self.from) / self.row(1);
            place.bottom = @max((end - self.from + self.row(1) - 1) / self.row(1), place.top + 1);
            place.shown = true;
        }
        for (0..self.days.len) |day| {
            var first: usize = 0;
            var last_row: usize = 0;
            var lanes: u8 = 0;
            for (0..n + 1) |i| {
                if (i < n and (!out[i].shown or self.entries[i].day != day)) continue;
                // A gap ends a group, which shares its number of lanes.
                if (i == n or out[i].top >= last_row) {
                    for (first..i) |k| {
                        if (out[k].shown and self.entries[k].day == day) out[k].lanes = @max(lanes, 1);
                    }
                    if (i == n) break;
                    first = i;
                    lanes = 0;
                }
                var lane: u8 = 0;
                search: while (true) : (lane += 1) {
                    for (first..i) |k| {
                        if (out[k].shown and self.entries[k].day == day and out[k].lane == lane and out[k].bottom > out[i].top) continue :search;
                    }
                    break;
                }
                out[i].lane = lane;
                lanes = @max(lanes, lane + 1);
                last_row = @max(last_row, out[i].bottom);
            }
        }
        return out[0..n];
    }

    fn body(area: Rect) Rect {
        const w = @min(gutter, area.width);
        return .init(area.x + w, area.y + @min(area.height, 1), area.width - w, area.height -| 1);
    }

    fn dayArea(self: *const Agenda, day: usize, area: Rect) Rect {
        const inside = body(area);
        const x0 = inside.width * day / self.days.len;
        const x1 = inside.width * (day + 1) / self.days.len;
        return .init(inside.x + @as(u16, @intCast(x0)), inside.y, @intCast(x1 - x0), inside.height);
    }

    /// The visible part of an entry.
    fn box(self: *const Agenda, i: usize, place: Place, area: Rect) Rect {
        if (!place.shown) return .{};
        const lane = self.dayArea(self.entries[i].day, area);
        // One column stays free as a line between the days.
        const w = lane.width -| 1;
        const x0 = @as(usize, w) * place.lane / place.lanes;
        const x1 = @as(usize, w) * (@as(usize, place.lane) + 1) / place.lanes;
        const top = @max(place.top, self.offset) - self.offset;
        const bottom = @min(place.bottom -| self.offset, lane.height);
        if (bottom <= top or x1 == x0) return .{};
        return .init(lane.x + 1 + @as(u16, @intCast(x0)), lane.y + @as(u16, @intCast(top)), @intCast(x1 - x0), @intCast(bottom - top));
    }

    /// Up and Down go to the entry before or after on the same day, Left and
    /// Right to another day. Page Up and Down scroll. Returns whether the
    /// key was consumed.
    pub fn handleKey(self: *Agenda, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        const window: Viewport = .{ .total = self.rowTotal(), .height = body(area).height, .offset = self.offset };
        if (key.is(.page_up) or key.is(.page_down)) {
            self.offset = window.scrolled(Viewport.Move.fromKey(key).?);
            return true;
        }
        if (self.selected >= self.entries.len) return false;
        const from = self.entries[self.selected];
        var found: ?usize = null;
        for (self.entries, 0..) |entry, i| {
            const better = switch (key.code) {
                .up => entry.day == from.day and i < self.selected,
                .down => entry.day == from.day and i > self.selected and found == null,
                // The nearest day with entries, at about the same time.
                .left => entry.day < from.day and (found == null or self.nearer(i, found.?)),
                .right => entry.day > from.day and (found == null or self.nearer(i, found.?)),
                else => return false,
            };
            if (better) found = i;
        }
        self.selected = found orelse return true;
        var storage: [max_entries]Place = undefined;
        const all = self.places(&storage);
        if (self.selected < all.len and all[self.selected].shown) self.offset = window.reveal(all[self.selected].top);
        return true;
    }

    fn nearer(self: *const Agenda, a: usize, b: usize) bool {
        const from = self.entries[self.selected];
        const x = self.entries[a];
        const y = self.entries[b];
        const dx = @max(x.day, from.day) - @min(x.day, from.day);
        const dy = @max(y.day, from.day) - @min(y.day, from.day);
        if (dx != dy) return dx < dy;
        return @abs(@as(i32, x.start) - from.start) < @abs(@as(i32, y.start) - from.start);
    }

    /// A left press selects an entry and the wheel scrolls. Returns whether
    /// the event was consumed.
    pub fn handleMouse(self: *Agenda, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or self.days.len == 0) return false;
        const window: Viewport = .{ .total = self.rowTotal(), .height = body(area).height, .offset = self.offset };
        if (event.scrolled(self.offset, window.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        var storage: [max_entries]Place = undefined;
        for (self.places(&storage), 0..) |place, i| {
            if (!self.box(i, place, area).contains(event.position())) continue;
            self.selected = i;
            return true;
        }
        return false;
    }

    pub fn render(self: Agenda, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.days.len == 0) return;
        const inside = body(area);
        for (self.days, 0..) |name, day| {
            const lane = self.dayArea(day, area);
            if (lane.width == 0) continue;
            (Content{ .text = name }).draw(.init(lane.x + 1, area.y, lane.width - 1, 1), buf, self.header_style, .left, "…");
            buf.fill(.init(lane.x, lane.y, 1, @intCast(@min(lane.height, self.rowTotal() -| self.offset))), "│", self.border_style);
        }
        for (0..inside.height) |i| {
            const r = self.offset +| i;
            if (r >= self.rowTotal()) break;
            const minute = self.from + self.row(r);
            // Every full hour, or each row when they are further apart.
            if (minute % 60 >= self.row(1) and self.row(1) < 60) continue;
            var scratch: [24]u8 = undefined;
            const shown = std.fmt.bufPrint(&scratch, "{d:0>2}:{d:0>2}", .{ minute / 60, minute % 60 }) catch continue;
            _ = buf.setString(area.x, inside.y + @as(u16, @intCast(i)), shown, @min(5, area.width), self.time_style);
        }
        var storage: [max_entries]Place = undefined;
        for (self.places(&storage), 0..) |place, i| {
            const cell = self.box(i, place, area);
            if (cell.isEmpty()) continue;
            const entry = self.entries[i];
            var st = entry.style;
            if (st.bg.eql(.default)) st = self.text_style.over(st).withBg(canvas.series_colors[i % canvas.series_colors.len]);
            buf.fill(cell, " ", st);
            const here = self.focused and i == self.selected;
            const top: Rect = .init(cell.x, cell.y, cell.width, 1);
            const title_style = if (here) self.selected_style.over(st) else st;
            if (here) buf.fill(top, " ", title_style);
            (Content{ .text = entry.title }).draw(top, buf, title_style, .left, "…");
            if (cell.height < 2) continue;
            var scratch: [48]u8 = undefined;
            const time = std.fmt.bufPrint(&scratch, "{d:0>2}:{d:0>2}-{d:0>2}:{d:0>2}", .{ entry.start / 60, entry.start % 60, entry.end / 60, entry.end % 60 }) catch continue;
            if (time.len <= cell.width) _ = buf.setString(cell.x, cell.y + 1, time, cell.width, st);
        }
        if (self.now) |now| if (now.day < self.days.len and now.minute >= self.from and now.minute < self.to) {
            const r = (now.minute - self.from) / self.row(1);
            const lane = self.dayArea(now.day, area);
            if (r >= self.offset and r - self.offset < lane.height and lane.width > 0) {
                const y = lane.y + @as(u16, @intCast(r - self.offset));
                _ = buf.setCell(lane.x, y, "▶", self.now_style);
                for (lane.x + 1..lane.right()) |x| {
                    if (std.mem.eql(u8, buf.getCell(@intCast(x), y).bytes(), " ") and buf.getCell(@intCast(x), y).style.bg.eql(.default))
                        _ = buf.setCell(@intCast(x), y, "─", self.now_style);
                }
            }
        };
    }
};

test "entries at the same time share the width" {
    const testing = std.testing;
    var agenda: Agenda = .{
        .entries = &.{
            .{ .title = "Prep", .start = 480, .end = 570 },
            .{ .title = "Call", .start = 510, .end = 540 },
            .{ .title = "Oven", .start = 540, .end = 550 },
            .{ .title = "Lunch", .start = 570, .end = 600 },
            .{ .title = "Order", .start = 500, .end = 560, .day = 1 },
        },
        .days = &.{ "Mon", "Tue" },
        .to = 600,
        .focused = true,
    };
    const area: Rect = .init(0, 0, 32, 5);
    try @import("../testing.zig").expectRender(testing.allocator, 32, 5, agenda,
        \\       Mon          Tue
        \\08:00 │Prep        │Order
        \\      │      Call  │08:20-09:20
        \\09:00 │      Oven  │
        \\      │Lunch       │
    );
    _ = agenda.handleKey(.{ .code = .right }, area);
    try testing.expectEqual(4, agenda.selected);
    _ = agenda.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(1, agenda.selected);
    try testing.expect(agenda.handleMouse(.{ .col = 8, .row = 4, .button = .left, .action = .press }, area));
    try testing.expectEqual(3, agenda.selected);
    const short: Rect = .init(0, 0, 32, 3);
    try testing.expect(agenda.handleKey(.{ .code = .up }, short));
    try testing.expectEqual(2, agenda.selected);
    try testing.expectEqual(1, agenda.offset);
    agenda.now = .{ .day = 1, .minute = 575 };
    for (0..14) |w| for (0..6) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        agenda.render(buf.area, &buf);
    };
}
