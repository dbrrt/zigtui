//! `Slider`: pick a value from a range along a track.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Slider = struct {
    value: i64 = 0,
    min: i64 = 0,
    max: i64 = 100,
    step: i64 = 1,
    focused: bool = false,
    style: Style = .{},
    filled_style: Style = .{},
    unfilled_style: Style = Style.default.withDim(),
    thumb_style: Style = .{},
    focused_thumb_style: Style = Style.default.withReverse(),
    filled_symbol: []const u8 = "━",
    unfilled_symbol: []const u8 = "─",
    thumb_symbol: []const u8 = "●",
    direction: geometry.Direction = .horizontal,
    /// The upper end of a range. When set there are two thumbs, and `value`
    /// is the lower one.
    high: ?i64 = null,
    /// The thumb that keys move.
    active: enum { low, high } = .low,
    /// Labels along the track, in order.
    ticks: []const Tick = &.{},
    tick_style: Style = Style.default.withDim(),
    dragging: bool = false,
    /// Append the value after the track.
    show_value: bool = true,
    /// Rendered after the value, e.g. "%".
    suffix: []const u8 = "",

    pub const Tick = struct { value: i64, label: []const u8 = "" };

    /// Moves the active thumb. The two never pass each other.
    pub fn setValue(self: *Slider, value: i64) void {
        const to = @max(self.min, @min(value, self.max));
        if (self.high) |high| {
            if (self.active == .high) {
                self.high = @max(to, self.value);
            } else self.value = @min(to, high);
        } else self.value = to;
    }

    fn activeValue(self: Slider) i64 {
        return if (self.active == .high) self.high orelse self.value else self.value;
    }

    /// Position along the track, in [0, 1].
    pub fn ratio(self: Slider) f32 {
        return self.ratioOf(self.value);
    }

    fn ratioOf(self: Slider, value: i64) f32 {
        const span = @as(i128, self.max) - self.min;
        if (span <= 0) return 0;
        const offset: f32 = @floatFromInt(@as(i128, @max(self.min, @min(value, self.max))) - self.min);
        return offset / @as(f32, @floatFromInt(span));
    }

    /// Left/Right step, Home/End jump to the bounds, PageUp/PageDown
    /// move in larger increments. With two thumbs, Space goes to the other.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Slider, key: Key) bool {
        if (!self.focused) return false;
        const at = self.activeValue();
        switch (key.code) {
            .left, .down => self.setValue(at -| self.step),
            .right, .up => self.setValue(at +| self.step),
            .page_down => self.setValue(at -| (self.step *| 10)),
            .page_up => self.setValue(at +| (self.step *| 10)),
            .home => self.setValue(self.min),
            .end => self.setValue(self.max),
            else => {
                if (self.high == null or !key.matches(' ', .{})) return false;
                self.active = if (self.active == .low) .high else .low;
            },
        }
        return true;
    }

    /// A left press moves the nearest thumb there and a drag takes it along.
    /// The wheel steps. Returns whether the event was consumed. `area` is
    /// the one passed to `render`.
    pub fn handleMouse(self: *Slider, event: MouseEvent, area: Rect) bool {
        const track = self.trackArea(area);
        if (!self.dragging) {
            if (!area.contains(event.position())) return false;
            if (event.action == .scroll_up or event.action == .scroll_down) {
                self.setValue(if (event.action == .scroll_up) self.activeValue() +| self.step else self.activeValue() -| self.step);
                return true;
            }
            if (!event.isLeft(.press) or !track.contains(event.position())) return false;
            const value = self.valueAt(track, event);
            if (self.high) |high| {
                // Of two in one place, the one that can go that way.
                const to_low = @abs(@as(i128, value) - self.value);
                const to_high = @abs(@as(i128, value) - high);
                self.active = if (to_low < to_high or (to_low == to_high and value < self.value)) .low else .high;
            }
            self.dragging = true;
        } else if (!event.isLeft(.drag)) {
            self.dragging = false;
            return event.isLeft(.release);
        }
        self.setValue(self.valueAt(track, event));
        return true;
    }

    /// The value at the mouse, on a whole step from `min`.
    fn valueAt(self: Slider, track: Rect, event: MouseEvent) i64 {
        const length: i128 = if (self.direction == .horizontal) track.width else track.height;
        const along: i128 = if (self.direction == .horizontal)
            event.col -| track.x
        else
            (track.bottom() -| 1) -| event.row;
        const span = @as(i128, self.max) - self.min;
        if (length < 2 or span <= 0) return self.min;
        const travel = length - 1;
        const step: i128 = @max(self.step, 1);
        const raw = @divFloor(@min(along, travel) * span * 2 + travel, travel * 2);
        // The end is always within reach.
        if (raw >= span) return self.max;
        return @intCast(self.min + @min(@divFloor(raw * 2 + step, step * 2) * step, span));
    }

    fn readout(self: Slider, scratch: []u8) []const u8 {
        if (!self.show_value) return "";
        const result = if (self.high) |high|
            std.fmt.bufPrint(scratch, " {d}–{d}{s}", .{ self.value, high, self.suffix })
        else
            std.fmt.bufPrint(scratch, " {d}{s}", .{ self.value, self.suffix });
        return result catch "";
    }

    /// The cells the thumbs move over.
    fn trackArea(self: Slider, area: Rect) Rect {
        if (area.isEmpty()) return .{};
        if (self.direction == .vertical) {
            // The value goes on the row below.
            const below: u16 = @intFromBool(self.show_value and area.height > 1);
            return .init(area.x, area.y, 1, area.height - below);
        }
        var scratch: [64]u8 = undefined;
        return .init(area.x, area.y, area.width -| text.width(self.readout(&scratch)), 1);
    }

    pub fn render(self: Slider, area: Rect, buf: *Buffer) void {
        const track = self.trackArea(area);
        if (track.isEmpty()) return;
        const horizontal = self.direction == .horizontal;
        const length = if (horizontal) track.width else track.height;

        // The thumb occupies one cell, so it travels one cell less.
        const low = self.cellOf(self.value, length);
        const high = if (self.high) |h| self.cellOf(h, length) else null;
        const filled_from = if (high == null) 0 else low;
        const filled_to = high orelse low;

        for (0..length) |cell| {
            const i: u16 = @intCast(cell);
            const on_low = i == low and !(high == low and self.active == .high);
            const symbol, const st = if (on_low or i == high) blk: {
                const active = if (on_low) self.active == .low or high == null else self.active == .high;
                break :blk .{ self.thumb_symbol, if (self.focused and active) self.focused_thumb_style else self.thumb_style };
            } else if (i >= filled_from and i < filled_to)
                .{ if (horizontal) self.filled_symbol else "┃", self.filled_style }
            else
                .{ if (horizontal) self.unfilled_symbol else "│", self.unfilled_style };
            const pos: geometry.Position = self.cellAt(track, i);
            _ = buf.setCell(pos.x, pos.y, symbol, st);
        }
        self.renderTicks(area, track, length, buf);

        var scratch: [64]u8 = undefined;
        const value = self.readout(&scratch);
        if (value.len == 0) return;
        if (horizontal) {
            _ = buf.setString(track.right(), area.y, value, area.right() - track.right(), self.style);
        } else if (track.bottom() < area.bottom()) {
            _ = buf.setString(area.x, track.bottom(), value[1..], area.width, self.style);
        }
    }

    fn cellOf(self: Slider, value: i64, length: u16) u16 {
        return @intFromFloat(@round(@as(f32, @floatFromInt(length - 1)) * self.ratioOf(value)));
    }

    /// Cell `i` of the track, counted from its low end.
    fn cellAt(self: Slider, track: Rect, i: u16) geometry.Position {
        return if (self.direction == .horizontal)
            .{ .x = track.x + i, .y = track.y }
        else
            .{ .x = track.x, .y = track.bottom() - 1 - i };
    }

    /// Labels go under a horizontal track, if there is a row for them, and
    /// to the right of a vertical one. One that would touch the last is
    /// left out.
    fn renderTicks(self: Slider, area: Rect, track: Rect, length: u16, buf: *Buffer) void {
        var free_from = area.x;
        for (self.ticks) |tick| {
            const pos = self.cellAt(track, self.cellOf(tick.value, length));
            if (self.direction == .vertical) {
                if (area.width > 2) _ = buf.setString(pos.x + 2, pos.y, tick.label, area.width - 2, self.tick_style);
                continue;
            }
            if (area.height < 2) return;
            const w = text.width(tick.label);
            if (w == 0 or w > area.width) continue;
            const x = std.math.clamp(pos.x -| w / 2, area.x, area.right() - w);
            if (x < free_from) continue;
            free_from = buf.setString(x, area.y + 1, tick.label, w, self.tick_style) + 1;
        }
    }
};

const testing = std.testing;

test "arrows step within the bounds" {
    var slider = Slider{ .value = 50, .focused = true };

    _ = slider.handleKey(.{ .code = .right });
    try testing.expectEqual(@as(i64, 51), slider.value);
    _ = slider.handleKey(.{ .code = .left });
    _ = slider.handleKey(.{ .code = .left });
    try testing.expectEqual(@as(i64, 49), slider.value);

    slider.value = 100;
    _ = slider.handleKey(.{ .code = .right });
    try testing.expectEqual(@as(i64, 100), slider.value);
}

test "page keys move in larger steps" {
    var slider = Slider{ .value = 50, .step = 2, .focused = true };
    _ = slider.handleKey(.{ .code = .page_up });
    try testing.expectEqual(@as(i64, 70), slider.value);
    _ = slider.handleKey(.{ .code = .page_down });
    try testing.expectEqual(@as(i64, 50), slider.value);
}

test "ratio maps the value onto the range" {
    try testing.expectEqual(@as(f32, 0), (Slider{ .value = 0 }).ratio());
    try testing.expectEqual(@as(f32, 0.5), (Slider{ .value = 50 }).ratio());
    try testing.expectEqual(@as(f32, 1), (Slider{ .value = 100 }).ratio());
    // A degenerate range does not divide by zero.
    try testing.expectEqual(@as(f32, 0), (Slider{ .min = 5, .max = 5 }).ratio());
}

test "the thumb sits at each end of the track" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (Slider{ .value = 0, .show_value = false }).render(buf.area, &buf);
    try testing.expectEqualStrings("●", buf.getCell(0, 0).bytes());

    buf.reset();
    (Slider{ .value = 100, .show_value = false }).render(buf.area, &buf);
    try testing.expectEqualStrings("●", buf.getCell(9, 0).bytes());
}

test "the track fills up to the thumb" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 11, 1));
    defer buf.deinit();

    (Slider{ .value = 50, .show_value = false }).render(buf.area, &buf);
    try testing.expectEqualStrings("━", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("●", buf.getCell(5, 0).bytes());
    try testing.expectEqualStrings("─", buf.getCell(10, 0).bytes());
}

test "the value readout is appended" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 1));
    defer buf.deinit();

    (Slider{ .value = 7, .suffix = "%" }).render(buf.area, &buf);
    try testing.expectEqualStrings("7", buf.getCell(10, 0).bytes());
    try testing.expectEqualStrings("%", buf.getCell(11, 0).bytes());
}

test "an unfocused slider ignores keys" {
    var slider = Slider{ .value = 5 };
    try testing.expect(!slider.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(i64, 5), slider.value);
}

const expectRender = @import("../testing.zig").expectRender;

test "a range has two thumbs that never pass each other" {
    var slider: Slider = .{ .value = 20, .high = 60, .max = 100, .step = 10, .focused = true, .ticks = &.{ .{ .value = 0, .label = "low" }, .{ .value = 100, .label = "high" } } };
    try expectRender(testing.allocator, 17, 2, slider, "──●━━━●──── 20–60\nlow     high");
    for (0..9) |_| _ = slider.handleKey(.{ .code = .right });
    try testing.expectEqual(60, slider.value);
    try testing.expect(slider.handleKey(.{ .code = .{ .char = ' ' } }));
    _ = slider.handleKey(.{ .code = .end });
    try testing.expectEqual(100, slider.high);
}

test "a vertical slider grows upward" {
    const slider: Slider = .{ .value = 5, .max = 10, .direction = .vertical, .ticks = &.{.{ .value = 10, .label = "max" }} };
    try expectRender(testing.allocator, 6, 6, slider, "│ max\n│\n●\n┃\n┃\n5");
}

test "the mouse takes the nearest thumb along" {
    var slider: Slider = .{ .value = 0, .high = 100, .step = 5, .show_value = false };
    const area: Rect = .init(1, 0, 11, 1);
    try testing.expect(slider.handleMouse(.{ .col = 9, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(80, slider.high);
    try testing.expect(slider.handleMouse(.{ .col = 0, .row = 5, .button = .left, .action = .drag }, area));
    try testing.expectEqual(0, slider.high);
    try testing.expect(slider.handleMouse(.{ .col = 0, .row = 5, .button = .left, .action = .release }, area));
    try testing.expect(slider.handleMouse(.{ .col = 5, .row = 0, .button = .left, .action = .press }, area));
    // Both were at 0, and only the upper one could move up.
    try testing.expectEqual(40, slider.high);
    try testing.expectEqual(0, slider.value);

    var odd: Slider = .{ .max = 10, .step = 4, .show_value = false };
    _ = odd.handleMouse(.{ .col = 11, .row = 0, .button = .left, .action = .press }, area);
    try testing.expectEqual(10, odd.value);
}
