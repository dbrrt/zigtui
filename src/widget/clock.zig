//! `Clock`: the time, a stopwatch or a countdown in large digits.

const BigText = @import("big_text.zig").BigText;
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

pub const Clock = struct {
    /// Milliseconds: since midnight, run so far, or left.
    ms: u64 = 0,
    mode: Mode = .time,
    /// Whether `advance` changes it.
    running: bool = true,
    /// What `reset` goes back to, such as the length of a countdown.
    initial_ms: u64 = 0,
    show_seconds: bool = true,
    twelve_hour: bool = false,
    focused: bool = false,
    alignment: rich.Alignment = .center,
    style: Style = .{},
    /// For a countdown that is over.
    done_style: Style = Style.default.withFg(.red),

    pub const Mode = enum { time, stopwatch, countdown };

    const day = 86_400_000;

    pub fn stopwatch() Clock {
        return .{ .mode = .stopwatch, .running = false };
    }

    pub fn countdown(ms: u64) Clock {
        return .{ .mode = .countdown, .ms = ms, .initial_ms = ms, .running = false };
    }

    /// Call it on each tick with the time that went by.
    pub fn advance(self: *Clock, elapsed_ms: u64) void {
        if (!self.running) return;
        switch (self.mode) {
            .time => self.ms = (self.ms +| elapsed_ms) % day,
            .stopwatch => self.ms +|= elapsed_ms,
            .countdown => {
                self.ms -|= elapsed_ms;
                if (self.ms == 0) self.running = false;
            },
        }
    }

    pub fn isDone(self: *const Clock) bool {
        return self.mode == .countdown and self.ms == 0;
    }

    pub fn reset(self: *Clock) void {
        self.ms = self.initial_ms;
        self.running = self.mode == .time;
    }

    /// Space starts and stops, and r resets. The time of day has neither.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Clock, key: Key) bool {
        if (!self.focused or self.mode == .time) return false;
        if (key.matches(' ', .{})) {
            self.running = !self.running and !self.isDone();
        } else if (key.matches('r', .{})) {
            self.reset();
        } else return false;
        return true;
    }

    /// The digits as text. `out` needs 32 bytes.
    pub fn write(self: *const Clock, out: []u8) []const u8 {
        // A countdown is over at 0:00, not a second later.
        const s = if (self.mode == .countdown) self.ms / 1000 + @intFromBool(self.ms % 1000 > 0) else self.ms / 1000;
        const h = s / 3600;
        const m = s / 60 % 60;
        const result = switch (self.mode) {
            .time => blk: {
                const hour = if (self.twelve_hour) (h + 11) % 12 + 1 else h % 24;
                const half = if (!self.twelve_hour) "" else if (h % 24 < 12) " AM" else " PM";
                break :blk if (self.show_seconds)
                    std.fmt.bufPrint(out, "{d:0>2}:{d:0>2}:{d:0>2}{s}", .{ hour, m, s % 60, half })
                else
                    std.fmt.bufPrint(out, "{d:0>2}:{d:0>2}{s}", .{ hour, m, half });
            },
            else => if (h > 0)
                std.fmt.bufPrint(out, "{d}:{d:0>2}:{d:0>2}", .{ h, m, s % 60 })
            else if (self.mode == .stopwatch)
                std.fmt.bufPrint(out, "{d:0>2}:{d:0>2}.{d}", .{ m, s % 60, self.ms / 100 % 10 })
            else
                std.fmt.bufPrint(out, "{d:0>2}:{d:0>2}", .{ m, s % 60 }),
        };
        return result catch out[0..0];
    }

    /// As large as fits, down to plain text.
    pub fn render(self: Clock, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var scratch: [32]u8 = undefined;
        const shown = self.write(&scratch);
        const st = if (self.isDone()) self.done_style.over(self.style) else self.style;
        for ([_]BigText{
            .{ .content = shown, .size = .full, .alignment = self.alignment, .style = st },
            .{ .content = shown, .size = .half, .alignment = self.alignment, .style = st },
        }) |big| {
            if (big.width() > area.width or big.height() > area.height) continue;
            big.render(.init(area.x, area.y + (area.height - big.height()) / 2, area.width, big.height()), buf);
            return;
        }
        (Content{ .text = shown }).draw(.init(area.x, area.y + area.height / 2, area.width, 1), buf, st, self.alignment, "");
    }
};

test "time, stopwatch and countdown" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var clock: Clock = .{ .ms = Clock.day - 1500 };
    try expectRender(testing.allocator, 8, 1, clock, "23:59:58");
    clock.advance(2000);
    try expectRender(testing.allocator, 8, 1, clock, "00:00:00");
    clock.twelve_hour = true;
    clock.show_seconds = false;
    try expectRender(testing.allocator, 8, 1, clock, "12:00 AM");

    var watch: Clock = .stopwatch();
    watch.focused = true;
    watch.advance(500);
    try testing.expectEqual(0, watch.ms);
    try testing.expect(watch.handleKey(.{ .code = .{ .char = ' ' } }));
    watch.advance(61_250);
    try expectRender(testing.allocator, 8, 1, watch, "01:01.2");
    _ = watch.handleKey(.{ .code = .{ .char = 'r' } });
    try testing.expect(watch.ms == 0 and !watch.running);

    var egg: Clock = .countdown(3000);
    egg.running = true;
    egg.advance(2500);
    try expectRender(testing.allocator, 5, 1, egg, "00:01");
    egg.advance(900);
    try testing.expect(egg.isDone() and !egg.running);
    try expectRender(testing.allocator, 20, 3, egg, " █▀█ █▀█ ▄ █▀█ █▀█\n █ █ █ █ ▄ █ █ █ █\n ▀▀▀ ▀▀▀   ▀▀▀ ▀▀▀");
}
