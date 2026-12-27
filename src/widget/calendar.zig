//! `Calendar`: a month to pick a day from.

const Date = @import("../date.zig").Date;
const Weekday = @import("../date.zig").Weekday;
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

pub const Calendar = struct {
    /// The day the cursor is on. Its month is the one shown.
    cursor: Date,
    selected: ?Date = null,
    today: ?Date = null,
    /// Days with something on them.
    marked: []const Date = &.{},
    /// First and last day of a range to show.
    range: ?[2]Date = null,
    /// Days that can be picked.
    min: ?Date = null,
    max: ?Date = null,
    first_weekday: Weekday = .monday,
    focused: bool = false,
    month_names: [12][]const u8 = .{ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" },
    /// From Monday on, two columns each.
    weekday_names: [7][]const u8 = .{ "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" },
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    header_style: Style = Style.default.withDim(),
    /// Days of other months and those that cannot be picked.
    disabled_style: Style = Style.default.withDim(),
    marked_style: Style = Style.default.withFg(.yellow).withBold(),
    today_style: Style = Style.default.withUnderline(),
    range_style: Style = Style.default.withBg(.bright_black).withUnderline(),
    selected_style: Style = Style.default.withReverse(),
    /// The cursor, when it is not on the selected day.
    focused_style: Style = Style.default.withFg(.black).withBg(.cyan).withBold().withUnderline(),

    pub const width = 20;
    pub const height = 8;

    fn allows(self: *const Calendar, date: Date) bool {
        if (self.min) |min| if (date.order(min) == .lt) return false;
        if (self.max) |max| if (date.order(max) == .gt) return false;
        return true;
    }

    fn goTo(self: *Calendar, date: Date) void {
        self.cursor = date;
        if (self.min) |min| {
            if (date.order(min) == .lt) self.cursor = min;
        }
        if (self.max) |max| {
            if (date.order(max) == .gt) self.cursor = max;
        }
    }

    /// The day in the top left corner.
    fn firstShown(self: *const Calendar) Date {
        const first: Date = .init(self.cursor.year, self.cursor.month, 1);
        const lead = @mod(@as(i64, @intFromEnum(first.weekday())) - @intFromEnum(self.first_weekday), 7);
        return first.addDays(-lead);
    }

    /// Arrows go by day and by week, Page Up and Down by month, Home and End
    /// to the ends of the month, and Enter or Space selects. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Calendar, key: Key) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        const at = self.cursor;
        self.goTo(switch (key.code) {
            .left => at.addDays(-1),
            .right => at.addDays(1),
            .up => at.addDays(-7),
            .down => at.addDays(7),
            .page_up => at.addMonths(-1),
            .page_down => at.addMonths(1),
            .home => .init(at.year, at.month, 1),
            .end => .init(at.year, at.month, Date.daysInMonth(at.year, at.month)),
            else => {
                if (!key.is(.enter) and !key.matches(' ', .{})) return false;
                if (self.allows(at)) self.selected = at;
                return true;
            },
        });
        return true;
    }

    /// A left press selects a day, or goes to another month on the arrows.
    /// The wheel goes by month. Returns whether the event was consumed.
    pub fn handleMouse(self: *Calendar, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        // Any place in the middle of a long list tells the two ways apart.
        if (event.scrolled(1000, 2000)) |to| {
            self.goTo(self.cursor.addMonths(if (to < 1000) -1 else 1));
            return true;
        }
        if (!event.isLeft(.press) or event.col - area.x >= width) return false;
        const row = event.row - area.y;
        if (row == 0) {
            if (event.col - area.x < 3) self.goTo(self.cursor.addMonths(-1));
            if (event.col - area.x >= width - 3) self.goTo(self.cursor.addMonths(1));
            return true;
        }
        if (row < 2 or row >= height) return false;
        const date = self.firstShown().addDays(@as(i64, row - 2) * 7 + (event.col - area.x) / 3);
        if (!self.allows(date)) return true;
        self.cursor = date;
        self.selected = date;
        return true;
    }

    pub fn render(self: Calendar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const inside: Rect = .init(area.x, area.y, @min(area.width, width), @min(area.height, height));
        var scratch: [64]u8 = undefined;
        const name = self.month_names[self.cursor.month - 1];
        const title = std.fmt.bufPrint(&scratch, "{s} {d}", .{ name, self.cursor.year }) catch name;
        const line: Rect = .init(inside.x, inside.y, inside.width, 1);
        (Content{ .text = title }).draw(line, buf, self.title_style, .center, "");
        (Content{ .text = "‹" }).draw(line, buf, self.header_style, .left, "");
        if (inside.width == width) (Content{ .text = "›" }).draw(line, buf, self.header_style, .right, "");

        const first = self.firstShown();
        for (0..7) |column| {
            const x = inside.x + @as(u16, @intCast(column)) * 3;
            if (x + 2 > inside.right()) return;
            const names = self.weekday_names[(column + @intFromEnum(self.first_weekday)) % 7];
            if (inside.height > 1) _ = buf.setString(x, inside.y + 1, names, 2, self.header_style);
            for (0..inside.height -| 2) |row| {
                const date = first.addDays(@intCast(row * 7 + column));
                const y = inside.y + 2 + @as(u16, @intCast(row));
                const st = self.dayStyle(date);
                var number: [4]u8 = undefined;
                _ = buf.setString(x, y, std.fmt.bufPrint(&number, "{d:>2}", .{date.day}) catch unreachable, 2, st);
                // A range goes on between its days.
                if (column < 6 and x + 2 < inside.right() and self.inRange(date) and self.inRange(date.addDays(1)))
                    _ = buf.setCell(x + 2, y, " ", self.range_style.over(self.style));
            }
        }
    }

    fn inRange(self: *const Calendar, date: Date) bool {
        const range = self.range orelse return false;
        return date.order(range[0]) != .lt and date.order(range[1]) != .gt;
    }

    fn dayStyle(self: *const Calendar, date: Date) Style {
        var st = self.style;
        for (self.marked) |mark| if (mark.eql(date)) {
            st = self.marked_style.over(st);
        };
        if (date.month != self.cursor.month or !self.allows(date)) st = self.disabled_style.over(self.style);
        if (self.today) |today| if (today.eql(date)) {
            st = self.today_style.over(st);
        };
        if (self.inRange(date)) st = self.range_style.over(st);
        if (self.selected) |selected| if (selected.eql(date)) return self.selected_style.over(st);
        if (self.focused and self.cursor.eql(date)) st = self.focused_style.over(st);
        return st;
    }
};

test "a month, moving and picking" {
    const testing = std.testing;
    var calendar: Calendar = .{ .cursor = .init(2027, 3, 31), .focused = true };
    const area: Rect = .init(0, 0, 20, 8);
    try @import("../testing.zig").expectRender(testing.allocator, 20, 8, calendar,
        \\‹    March 2027    ›
        \\Mo Tu We Th Fr Sa Su
        \\ 1  2  3  4  5  6  7
        \\ 8  9 10 11 12 13 14
        \\15 16 17 18 19 20 21
        \\22 23 24 25 26 27 28
        \\29 30 31  1  2  3  4
        \\ 5  6  7  8  9 10 11
    );
    _ = calendar.handleKey(.{ .code = .page_up });
    try testing.expectEqual(Date.init(2027, 2, 28), calendar.cursor);
    calendar.first_weekday = .sunday;
    try testing.expectEqual(Date.init(2027, 1, 31), calendar.firstShown());
    try testing.expect(calendar.handleMouse(.{ .col = 4, .row = 2, .button = .left, .action = .press }, area));
    try testing.expectEqual(Date.init(2027, 2, 1), calendar.selected.?);
    try testing.expect(calendar.handleMouse(.{ .col = 19, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(3, calendar.cursor.month);
    calendar.max = .init(2027, 3, 4);
    _ = calendar.handleKey(.{ .code = .end });
    try testing.expectEqual(Date.init(2027, 3, 4), calendar.cursor);
    calendar.range = .{ .init(2027, 3, 2), .init(2027, 3, 9) };
    for (0..22) |w| for (0..9) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        calendar.render(buf.area, &buf);
    };
}
