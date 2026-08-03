//! `Slider`: pick a value from a range along a track.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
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
    /// Append the value after the track.
    show_value: bool = true,
    /// Rendered after the value, e.g. "%".
    suffix: []const u8 = "",

    pub fn set(self: *Slider, value: i64) void {
        self.value = std.math.clamp(value, self.min, self.max);
    }

    /// Position along the track, in [0, 1].
    pub fn ratio(self: Slider) f32 {
        const span = self.max - self.min;
        if (span <= 0) return 0;
        const offset: f32 = @floatFromInt(std.math.clamp(self.value, self.min, self.max) - self.min);
        return offset / @as(f32, @floatFromInt(span));
    }

    /// Left/Right step, Home/End jump to the bounds, PageUp/PageDown
    /// move in larger increments. Returns whether the key was consumed.
    pub fn handleKey(self: *Slider, key: Key) bool {
        if (!self.focused) return false;
        switch (key.code) {
            .left, .down => {
                self.set(self.value -| self.step);
                return true;
            },
            .right, .up => {
                self.set(self.value +| self.step);
                return true;
            },
            .page_down => {
                self.set(self.value -| (self.step *| 10));
                return true;
            },
            .page_up => {
                self.set(self.value +| (self.step *| 10));
                return true;
            },
            .home => {
                self.value = self.min;
                return true;
            },
            .end => {
                self.value = self.max;
                return true;
            },
            else => return false,
        }
    }

    pub fn render(self: Slider, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const y = area.y;

        // Reserve room for the value readout on the right.
        var scratch: [32]u8 = undefined;
        var readout: []const u8 = "";
        if (self.show_value) {
            readout = std.fmt.bufPrint(&scratch, " {d}{s}", .{ self.value, self.suffix }) catch "";
        }
        const track_span = area.width -| @as(u16, @intCast(text.width(readout)));
        if (track_span == 0) return;

        // The thumb occupies one cell, so it travels track_span-1 cells.
        const travel: u16 = track_span - 1;
        const thumb_at: u16 = @intFromFloat(@round(@as(f32, @floatFromInt(travel)) * self.ratio()));

        var i: u16 = 0;
        while (i < track_span) : (i += 1) {
            if (i == thumb_at) {
                _ = buf.setCell(
                    area.x + i,
                    y,
                    self.thumb_symbol,
                    if (self.focused) self.focused_thumb_style else self.thumb_style,
                );
            } else if (i < thumb_at) {
                _ = buf.setCell(area.x + i, y, self.filled_symbol, self.filled_style);
            } else {
                _ = buf.setCell(area.x + i, y, self.unfilled_symbol, self.unfilled_style);
            }
        }

        if (readout.len > 0)
            _ = buf.setString(area.x + track_span, y, readout, area.right() -| (area.x + track_span), self.style);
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
