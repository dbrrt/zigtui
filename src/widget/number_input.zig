//! `NumberInput`: an integer field with bounds, stepping and typing.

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

pub const NumberInput = struct {
    value: i64 = 0,
    min: i64 = 0,
    max: i64 = 999,
    step: i64 = 1,
    focused: bool = false,
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    arrow_style: Style = Style.default.withDim(),
    /// Rendered after the number, e.g. " kg".
    suffix: []const u8 = "",
    /// Draw ▴▾ hints on the right.
    show_arrows: bool = true,

    /// Assigns a value, clamped into range.
    pub fn set(self: *NumberInput, value: i64) void {
        self.value = std.math.clamp(value, self.min, self.max);
    }

    pub fn increment(self: *NumberInput) void {
        self.set(self.value +| self.step);
    }

    pub fn decrement(self: *NumberInput) void {
        self.set(self.value -| self.step);
    }

    /// Up/Right step up, Down/Left step down, Home/End jump to the
    /// bounds, digits type a value and Backspace removes a digit.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *NumberInput, key: Key) bool {
        if (!self.focused) return false;

        switch (key.code) {
            .up, .right => {
                self.increment();
                return true;
            },
            .down, .left => {
                self.decrement();
                return true;
            },
            .page_up => {
                self.set(self.value +| (self.step *| 10));
                return true;
            },
            .page_down => {
                self.set(self.value -| (self.step *| 10));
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
            .backspace => {
                // Typing backwards: drop the last digit.
                self.set(@divTrunc(self.value, 10));
                return true;
            },
            .delete => {
                self.set(0);
                return true;
            },
            .char => |cp| {
                if (key.mods.ctrl or key.mods.alt) return false;
                if (cp >= '0' and cp <= '9') {
                    const digit: i64 = @intCast(cp - '0');
                    // Append the digit, keeping the sign.
                    const shifted = if (self.value < 0)
                        self.value *| 10 -| digit
                    else
                        self.value *| 10 +| digit;
                    self.set(shifted);
                    return true;
                }
                if (cp == '-' and self.min < 0) {
                    self.set(-self.value);
                    return true;
                }
                return false;
            },
            else => return false,
        }
    }

    pub fn render(self: NumberInput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = if (self.focused) self.focused_style else self.style;
        buf.fill(.init(area.x, area.y, area.width, 1), " ", st);

        var scratch: [24]u8 = undefined;
        const digits = std.fmt.bufPrint(&scratch, "{d}", .{self.value}) catch "?";

        var x = buf.setString(area.x, area.y, digits, area.width, st);
        if (self.suffix.len > 0)
            x = buf.setString(x, area.y, self.suffix, area.right() -| x, st);

        // Arrows sit at the right edge and only when they fit.
        if (self.show_arrows and area.width >= text.width(digits) + 3) {
            const up = if (self.value < self.max) "▴" else " ";
            const down = if (self.value > self.min) "▾" else " ";
            _ = buf.setString(area.right() - 2, area.y, up, 1, self.arrow_style);
            _ = buf.setString(area.right() - 1, area.y, down, 1, self.arrow_style);
        }
    }
};

const testing = std.testing;

fn charKey(c: u21) Key {
    return .{ .code = .{ .char = c } };
}

test "stepping respects the bounds" {
    var input = NumberInput{ .value = 9, .min = 0, .max = 10, .focused = true };

    _ = input.handleKey(.{ .code = .up });
    try testing.expectEqual(@as(i64, 10), input.value);
    // Already at the top, so this is a no-op rather than an overflow.
    _ = input.handleKey(.{ .code = .up });
    try testing.expectEqual(@as(i64, 10), input.value);

    input.value = 0;
    _ = input.handleKey(.{ .code = .down });
    try testing.expectEqual(@as(i64, 0), input.value);
}

test "typing digits builds a value" {
    var input = NumberInput{ .min = 0, .max = 999, .focused = true };

    try testing.expect(input.handleKey(charKey('1')));
    try testing.expect(input.handleKey(charKey('2')));
    try testing.expect(input.handleKey(charKey('3')));
    try testing.expectEqual(@as(i64, 123), input.value);

    _ = input.handleKey(.{ .code = .backspace });
    try testing.expectEqual(@as(i64, 12), input.value);
}

test "typing past the maximum clamps instead of wrapping" {
    var input = NumberInput{ .min = 0, .max = 50, .focused = true };
    _ = input.handleKey(charKey('9'));
    _ = input.handleKey(charKey('9'));
    try testing.expectEqual(@as(i64, 50), input.value);
}

test "home and end jump to the bounds" {
    var input = NumberInput{ .value = 5, .min = 1, .max = 99, .focused = true };
    _ = input.handleKey(.{ .code = .end });
    try testing.expectEqual(@as(i64, 99), input.value);
    _ = input.handleKey(.{ .code = .home });
    try testing.expectEqual(@as(i64, 1), input.value);
}

test "negation only applies when negatives are in range" {
    var signed = NumberInput{ .value = 5, .min = -10, .max = 10, .focused = true };
    try testing.expect(signed.handleKey(charKey('-')));
    try testing.expectEqual(@as(i64, -5), signed.value);

    var unsigned = NumberInput{ .value = 5, .min = 0, .max = 10, .focused = true };
    try testing.expect(!unsigned.handleKey(charKey('-')));
    try testing.expectEqual(@as(i64, 5), unsigned.value);
}

test "an unfocused input ignores keys" {
    var input = NumberInput{ .value = 3 };
    try testing.expect(!input.handleKey(.{ .code = .up }));
    try testing.expectEqual(@as(i64, 3), input.value);
}

test "render shows the value, suffix and arrows" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (NumberInput{ .value = 42, .min = 0, .max = 99, .suffix = " kg" }).render(buf.area, &buf);

    try testing.expectEqualStrings("4", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("k", buf.getCell(3, 0).bytes());
    try testing.expectEqualStrings("▴", buf.getCell(8, 0).bytes());
    try testing.expectEqualStrings("▾", buf.getCell(9, 0).bytes());
}

test "arrows hide at the bounds" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 8, 1));
    defer buf.deinit();

    (NumberInput{ .value = 0, .min = 0, .max = 5 }).render(buf.area, &buf);
    // Nothing below the minimum, so no down arrow.
    try testing.expectEqualStrings("▴", buf.getCell(6, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(7, 0).bytes());
}
