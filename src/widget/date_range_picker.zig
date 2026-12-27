//! `DateRangePicker`: a first and a last day, with presets.

const Calendar = @import("calendar.zig").Calendar;
const Date = @import("../date.zig").Date;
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

pub const DateRangePicker = struct {
    /// Its cursor is where picking starts.
    calendar: Calendar,
    start: ?Date = null,
    end: ?Date = null,
    /// Keys 1 to 9 take the first ones. They need `calendar.today`.
    presets: []const Preset = &default_presets,
    focused: bool = false,
    label_style: Style = .{},
    key_style: Style = Style.default.withDim(),
    value_style: Style = Style.default.withBold(),
    placeholder_style: Style = Style.default.withDim(),

    /// Days counted from today, such as -6 and 0 for the last 7 days.
    pub const Preset = struct { name: []const u8, from: i32, to: i32 };

    pub const default_presets = [_]Preset{
        .{ .name = "Today", .from = 0, .to = 0 },
        .{ .name = "Yesterday", .from = -1, .to = -1 },
        .{ .name = "Last 7 days", .from = -6, .to = 0 },
        .{ .name = "Last 30 days", .from = -29, .to = 0 },
    };

    /// Both ends, or null until both are picked.
    pub fn value(self: *const DateRangePicker) ?[2]Date {
        return .{ self.start orelse return null, self.end orelse return null };
    }

    pub fn takePreset(self: *DateRangePicker, i: usize) void {
        const today = self.calendar.today orelse return;
        if (i >= self.presets.len) return;
        self.start = today.addDays(self.presets[i].from);
        self.end = today.addDays(self.presets[i].to);
        self.calendar.cursor = self.end.?;
    }

    fn pick(self: *DateRangePicker, date: Date) void {
        self.calendar.selected = null;
        if (self.start == null or self.end != null) {
            self.start = date;
            self.end = null;
            return;
        }
        self.end = date;
        // Picked the wrong way round.
        if (date.order(self.start.?) == .lt) std.mem.swap(?Date, &self.start, &self.end);
    }

    /// As in `Calendar`: the first Enter picks one end and the second the
    /// other. Escape starts over. Returns whether the key was consumed.
    pub fn handleKey(self: *DateRangePicker, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.escape) and self.start != null and self.end == null) {
            self.start = null;
            return true;
        }
        if (key.code == .char and key.code.char >= '1' and key.code.char <= '9' and !key.mods.ctrl and !key.mods.alt) {
            self.takePreset(key.code.char - '1');
            return true;
        }
        self.calendar.focused = true;
        self.calendar.selected = null;
        if (!self.calendar.handleKey(key)) return false;
        if (self.calendar.selected) |date| self.pick(date);
        return true;
    }

    /// A left press picks a day or a preset. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *DateRangePicker, event: MouseEvent, area: Rect) bool {
        const parts = self.areas(area);
        if (parts.presets.contains(event.position()) and event.isLeft(.press)) {
            const row = event.row - parts.presets.y;
            if (row >= self.presets.len) return false;
            self.takePreset(row);
            return true;
        }
        self.calendar.selected = null;
        if (!self.calendar.handleMouse(event, parts.calendar)) return false;
        if (self.calendar.selected) |date| self.pick(date);
        return true;
    }

    const Areas = struct { presets: Rect, calendar: Rect, summary: Rect };

    fn areas(self: *const DateRangePicker, area: Rect) Areas {
        var widest: u16 = 0;
        for (self.presets) |preset| widest = @max(widest, text.width(preset.name) +| 4);
        const beside = widest +| Calendar.width <= area.width;
        const x = if (beside) widest else 0;
        const h = @min(area.height, Calendar.height);
        return .{
            .presets = if (beside) .init(area.x, area.y, widest, h) else .{},
            .calendar = .init(area.x + x, area.y, @min(area.width, Calendar.width), h),
            .summary = .init(area.x, area.y + h, area.width, @min(area.height - h, 1)),
        };
    }

    pub fn render(self: DateRangePicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const parts = self.areas(area);
        for (self.presets[0..@min(self.presets.len, parts.presets.height)], 0..) |preset, i| {
            const y = parts.presets.y + @as(u16, @intCast(i));
            var scratch: [4]u8 = undefined;
            if (i < 9) _ = buf.setString(parts.presets.x, y, std.fmt.bufPrint(&scratch, "{d}", .{i + 1}) catch unreachable, 1, self.key_style);
            _ = buf.setString(parts.presets.x + 2, y, preset.name, parts.presets.width - 2, self.label_style);
        }
        var calendar = self.calendar;
        calendar.focused = self.focused;
        calendar.selected = self.start;
        if (self.start) |start| {
            const other = self.end orelse calendar.cursor;
            calendar.range = if (other.order(start) == .lt) .{ other, start } else .{ start, other };
        }
        calendar.render(parts.calendar, buf);

        var scratch: [64]u8 = undefined;
        var a: [16]u8 = undefined;
        var b: [16]u8 = undefined;
        const shown, const st = if (self.value()) |range| blk: {
            const days = range[1].toDays() - range[0].toDays() + 1;
            break :blk .{ std.fmt.bufPrint(&scratch, "{s} – {s} ({d})", .{ range[0].write(&a), range[1].write(&b), days }) catch unreachable, self.value_style };
        } else if (self.start) |start|
            .{ std.fmt.bufPrint(&scratch, "{s} – …", .{start.write(&a)}) catch unreachable, self.value_style }
        else
            .{ "… – …", self.placeholder_style };
        (Content{ .text = shown }).draw(parts.summary, buf, st, .left, "");
    }
};

test "both ends, in either order, and presets" {
    const testing = std.testing;
    var picker: DateRangePicker = .{ .calendar = .{ .cursor = .init(2027, 3, 10), .today = .init(2027, 3, 12) }, .focused = true };
    for ([_]Key.Code{ .enter, .up, .enter }) |code| try testing.expect(picker.handleKey(.{ .code = code }));
    try testing.expectEqual([2]Date{ .init(2027, 3, 3), .init(2027, 3, 10) }, picker.value().?);
    try @import("../testing.zig").expectRender(testing.allocator, 36, 9, picker,
        \\1 Today         ‹    March 2027    ›
        \\2 Yesterday     Mo Tu We Th Fr Sa Su
        \\3 Last 7 days    1  2  3  4  5  6  7
        \\4 Last 30 days   8  9 10 11 12 13 14
        \\                15 16 17 18 19 20 21
        \\                22 23 24 25 26 27 28
        \\                29 30 31  1  2  3  4
        \\                 5  6  7  8  9 10 11
        \\2027-03-03 – 2027-03-10 (8)
    );
    _ = picker.handleKey(.{ .code = .{ .char = '3' } });
    try testing.expectEqual([2]Date{ .init(2027, 3, 6), .init(2027, 3, 12) }, picker.value().?);
    const area: Rect = .init(0, 0, 36, 9);
    try testing.expect(picker.handleMouse(.{ .col = 16, .row = 2, .button = .left, .action = .press }, area));
    try testing.expectEqual(null, picker.value());
    try testing.expect(picker.handleKey(.{ .code = .escape }));
    try testing.expect(!picker.handleKey(.{ .code = .escape }));
    try testing.expect(picker.handleMouse(.{ .col = 5, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(Date.init(2027, 3, 12), picker.start.?);
}
