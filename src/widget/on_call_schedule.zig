//! `OnCallSchedule`: who is on call when, a row for each person and a line
//! where now is.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const OnCallShift = struct {
    person: []const u8,
    /// In hours from the start of the schedule.
    start: u32,
    hours: u32,
};

pub const OnCallSchedule = struct {
    /// Ordered by their start.
    shifts: []const OnCallShift = &.{},
    /// Names of the days from the start on.
    days: []const []const u8 = &.{},
    /// In hours from the start.
    now: ?u32 = null,
    name_width: u16 = 10,
    style: Style = .{},
    heading_style: Style = Style.default.withDim(),
    shift_style: Style = Style.default.withFg(.blue),
    active_style: Style = Style.default.withFg(.green).withBold(),
    now_style: Style = Style.default.withFg(.red),
    line_style: Style = Style.default.withDim(),

    /// The shift that covers an hour.
    pub fn at(self: OnCallSchedule, hour: u32) ?usize {
        for (self.shifts, 0..) |shift, i| {
            if (shift.start <= hour and hour < shift.start +| shift.hours) return i;
        }
        return null;
    }

    fn isFirst(self: OnCallSchedule, i: usize) bool {
        for (self.shifts[0..i]) |shift| if (std.mem.eql(u8, shift.person, self.shifts[i].person)) return false;
        return true;
    }

    pub fn render(self: OnCallSchedule, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.days.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = @min(@max(rows.widest(self.shifts, "person", self.name_width), 3), area.width / 3);
        const strip = rows.skip(area, names + 1);
        if (strip.isEmpty()) return;
        const hours: u64 = @as(u64, self.days.len) * 24;
        const scale = struct {
            width: u64,
            hours: u64,
            fn x(s: @This(), hour: u64) u16 {
                return @intCast(@min(hour * s.width / s.hours, s.width));
            }
        }{ .width = strip.width, .hours = hours };

        const heading = self.heading_style.over(self.style);
        for (self.days, 0..) |day, i| {
            const from = scale.x(i * 24);
            const width = scale.x((i + 1) * 24) - from;
            const top = rows.first(rows.skip(rows.rowRect(strip, 0), from), width -| 1);
            rows.cut(top, day, heading, buf);
        }
        var k: usize = 1;
        for (self.shifts, 0..) |shift, i| {
            if (!self.isFirst(i)) continue;
            if (k >= area.height) break;
            const row = rows.rowRect(strip, k);
            buf.fill(row, "·", self.line_style.over(self.style));
            var on = false;
            for (self.shifts) |other| {
                if (!std.mem.eql(u8, other.person, shift.person)) continue;
                const active = self.now != null and other.start <= self.now.? and self.now.? < other.start +| other.hours;
                on = on or active;
                const from = scale.x(other.start);
                const to = scale.x(@as(u64, other.start) + other.hours);
                const span = rows.first(rows.skip(row, from), @max(to, from +| 1) - from);
                const st = (if (active) self.active_style else self.shift_style).over(self.style);
                buf.fill(span, "━", st);
                if (other.hours > 0) buf.fill(rows.first(span, 1), "┣", st);
            }
            rows.cut(.init(area.x, row.y, names, 1), shift.person, if (on) self.active_style.over(self.style) else self.style, buf);
            k += 1;
        }
        const now = self.now orelse return;
        if (now >= hours) return;
        const x = strip.x + @min(scale.x(now), strip.width - 1);
        for (1..k) |y| _ = buf.setString(x, area.y + @as(u16, @intCast(y)), "┃", 1, self.now_style.over(self.style));
        _ = buf.setString(x, area.y, "▼", 1, self.now_style.over(self.style));
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "one row for each person" {
    const schedule: OnCallSchedule = .{ .days = &.{ "Mon", "Tue", "Wed" }, .now = 30, .shifts = &.{
        .{ .person = "Ada", .start = 0, .hours = 24 },
        .{ .person = "Grace", .start = 24, .hours = 24 },
        .{ .person = "Ada", .start = 48, .hours = 24 },
    } };
    try expectRender(testing.allocator, 24, 3, schedule,
        \\      Mon   T▼e   Wed
        \\Ada   ┣━━━━━·┃····┣━━━━━
        \\Grace ······┣┃━━━━······
    );
    try testing.expectEqual(1, schedule.at(30));
}
