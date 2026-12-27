//! `TimePicker`: hours, minutes and seconds.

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

pub const TimePicker = struct {
    /// 0 to 23, also when shown with 12 hours.
    hour: u8 = 0,
    minute: u8 = 0,
    second: u8 = 0,
    part: Part = .hour,
    show_seconds: bool = false,
    twelve_hour: bool = false,
    /// Up and Down change the minutes by this many.
    minute_step: u8 = 1,
    focused: bool = false,
    /// Whether the next digit is the second one of a number.
    typing: bool = false,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),

    pub const Part = enum { hour, minute, second, half };

    pub fn secondsOfDay(self: TimePicker) u32 {
        return @as(u32, self.hour) * 3600 + @as(u32, self.minute) * 60 + self.second;
    }

    fn has(self: *const TimePicker, part: Part) bool {
        return switch (part) {
            .hour, .minute => true,
            .second => self.show_seconds,
            .half => self.twelve_hour,
        };
    }

    fn go(self: *TimePicker, forward: bool) bool {
        var i: usize = @intFromEnum(self.part);
        while (if (forward) i < 3 else i > 0) {
            i = if (forward) i + 1 else i - 1;
            if (!self.has(@enumFromInt(i))) continue;
            self.part = @enumFromInt(i);
            return true;
        }
        return false;
    }

    fn shownHour(self: *const TimePicker) u8 {
        return if (self.twelve_hour) (self.hour + 11) % 12 + 1 else self.hour;
    }

    fn step(self: *TimePicker, up: bool) void {
        switch (self.part) {
            .hour => self.hour = turned(self.hour, 24, 1, up),
            .minute => self.minute = turned(self.minute, 60, @max(self.minute_step, 1), up),
            .second => self.second = turned(self.second, 60, 1, up),
            .half => self.hour = (self.hour + 12) % 24,
        }
    }

    /// The next multiple of `by`, starting over at the end.
    fn turned(value: u8, count: u8, by: u8, up: bool) u8 {
        if (up) {
            const next = @as(u16, value / by + 1) * by;
            return if (next >= count) 0 else @intCast(next);
        }
        if (value == 0) return (count - 1) / by * by;
        return (value - 1) / by * by;
    }

    fn digit(self: *TimePicker, d: u8) void {
        const old = switch (self.part) {
            .hour => self.shownHour(),
            .minute => self.minute,
            .second => self.second,
            .half => return,
        };
        const limit: u8 = if (self.part != .hour) 59 else if (self.twelve_hour) 12 else 23;
        const joined = if (self.typing) old * 10 + d else d;
        const value = if (joined <= limit) joined else d;
        switch (self.part) {
            .hour => self.hour = if (self.twelve_hour) value % 12 + (if (self.hour >= 12) @as(u8, 12) else 0) else value,
            .minute => self.minute = value,
            .second => self.second = value,
            .half => unreachable,
        }
        // On to the next part once no other digit fits.
        const done = self.typing or value * 10 > limit;
        self.typing = !done;
        if (done and self.has(.second) or done and self.part == .hour) _ = self.go(true);
    }

    /// Digits type, Up and Down change the part under the cursor, and Left
    /// and Right go to the next one. A and P choose the half of the day.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *TimePicker, key: Key) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        const typing = self.typing;
        self.typing = false;
        switch (key.code) {
            .up => self.step(true),
            .down => self.step(false),
            .left => return self.go(false),
            .right => return self.go(true),
            .char => |c| switch (c) {
                '0'...'9' => {
                    self.typing = typing;
                    self.digit(@intCast(c - '0'));
                },
                ':' => _ = self.go(true),
                'a', 'A', 'p', 'P' => {
                    if (!self.twelve_hour) return false;
                    self.hour = self.hour % 12 + @as(u8, if (c == 'p' or c == 'P') 12 else 0);
                },
                else => return false,
            },
            else => return false,
        }
        return true;
    }

    fn column(self: *const TimePicker, part: Part) u16 {
        return switch (part) {
            .hour => 0,
            .minute => 3,
            .second => 6,
            .half => if (self.show_seconds) 9 else 6,
        };
    }

    pub fn width(self: *const TimePicker) u16 {
        return 5 + @as(u16, if (self.show_seconds) 3 else 0) + @as(u16, if (self.twelve_hour) 3 else 0);
    }

    /// A left press goes to a part, and the wheel changes the one under it.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *TimePicker, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or event.row != area.y) return false;
        const wheel = event.scrolled(1000, 2000);
        if (wheel == null and !event.isLeft(.press)) return false;
        for (std.enums.values(Part)) |part| {
            const x = area.x + self.column(part);
            if (!self.has(part) or event.col < x or event.col >= x + 2) continue;
            self.part = part;
            self.typing = false;
            if (wheel) |to| self.step(to < 1000);
            return true;
        }
        return false;
    }

    pub fn render(self: TimePicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        for (std.enums.values(Part)) |part| {
            if (!self.has(part)) continue;
            const x = self.column(part);
            if (x >= area.width) return;
            if (x > 0) _ = buf.setString(area.x + x - 1, area.y, if (part == .half) " " else ":", 1, self.style);
            var scratch: [4]u8 = undefined;
            const shown = switch (part) {
                .hour => std.fmt.bufPrint(&scratch, "{d:0>2}", .{self.shownHour()}) catch unreachable,
                .minute => std.fmt.bufPrint(&scratch, "{d:0>2}", .{self.minute}) catch unreachable,
                .second => std.fmt.bufPrint(&scratch, "{d:0>2}", .{self.second}) catch unreachable,
                .half => if (self.hour < 12) "AM" else "PM",
            };
            _ = buf.setString(area.x + x, area.y, shown, area.width - x, if (self.focused and part == self.part) self.selected_style else self.style);
        }
    }
};

test "a time is typed and turned" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var time: TimePicker = .{ .focused = true, .show_seconds = true };
    for ("9") |c| try testing.expect(time.handleKey(.{ .code = .{ .char = c } }));
    for ("415") |c| _ = time.handleKey(.{ .code = .{ .char = c } });
    try expectRender(testing.allocator, 12, 1, time, "09:41:05");
    try testing.expectEqual(9 * 3600 + 41 * 60 + 5, time.secondsOfDay());
    time.twelve_hour = true;
    _ = time.handleKey(.{ .code = .{ .char = 'p' } });
    try expectRender(testing.allocator, 12, 1, time, "09:41:05 PM");
    try testing.expectEqual(21, time.hour);
    time.part = .hour;
    for ("12") |c| _ = time.handleKey(.{ .code = .{ .char = c } });
    try testing.expectEqual(12, time.hour);
    try testing.expectEqual(.minute, time.part);
    time.minute_step = 15;
    _ = time.handleKey(.{ .code = .up });
    try testing.expectEqual(45, time.minute);
    _ = time.handleKey(.{ .code = .up });
    try testing.expectEqual(0, time.minute);
    _ = time.handleKey(.{ .code = .down });
    try testing.expectEqual(45, time.minute);
    try testing.expect(time.handleMouse(.{ .col = 9, .row = 0, .button = .left, .action = .press }, .init(0, 0, 12, 1)));
    _ = time.handleKey(.{ .code = .up });
    try testing.expectEqual(0, time.hour);
    try expectRender(testing.allocator, 12, 1, time, "12:45:05 AM");
    try testing.expect(!time.handleKey(.{ .code = .right }));
    try testing.expectEqual(11, time.width());
}
