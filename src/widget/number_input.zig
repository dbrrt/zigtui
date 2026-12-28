//! `NumberInput`: a number field with bounds, stepping and typing.
//!
//! The value is a whole number. With `decimals` it counts the smallest
//! unit, so 1250 with two decimals reads 12.50 and never rounds.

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

pub const NumberInput = struct {
    value: i64 = 0,
    min: i64 = 0,
    max: i64 = 999,
    step: i64 = 1,
    focused: bool = false,
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    arrow_style: Style = Style.default.withDim(),
    /// Digits after the decimal point. Typed digits come in from the right,
    /// as on a cash register.
    decimals: u8 = 0,
    decimal_point: []const u8 = ".",
    /// Goes between groups of three digits, e.g. ",".
    separator: []const u8 = "",
    /// Rendered before the number, e.g. "$".
    prefix: []const u8 = "",
    /// Rendered after the number, e.g. " kg".
    suffix: []const u8 = "",
    /// Draw ▴▾ hints on the right.
    show_arrows: bool = true,

    /// Assigns a value, clamped into range.
    pub fn setValue(self: *NumberInput, value: i64) void {
        self.value = @max(self.min, @min(value, self.max));
    }

    pub fn increment(self: *NumberInput) void {
        self.setValue(self.value +| self.step);
    }

    pub fn decrement(self: *NumberInput) void {
        self.setValue(self.value -| self.step);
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
                self.setValue(self.value +| (self.step *| 10));
                return true;
            },
            .page_down => {
                self.setValue(self.value -| (self.step *| 10));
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
                self.setValue(@divTrunc(self.value, 10));
                return true;
            },
            .delete => {
                self.setValue(0);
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
                    self.setValue(shifted);
                    return true;
                }
                if (cp == '-' and self.min < 0) {
                    self.setValue(0 -| self.value);
                    return true;
                }
                return false;
            },
            else => return false,
        }
    }

    /// The number as shown, with its prefix and suffix.
    pub fn format(self: NumberInput, w: *std.Io.Writer) std.Io.Writer.Error!void {
        var scratch: [24]u8 = undefined;
        const digits = std.fmt.bufPrint(&scratch, "{d}", .{@abs(self.value)}) catch unreachable;
        if (self.value < 0) try w.writeByte('-');
        try w.writeAll(self.prefix);
        // Pad so there is a digit before the point.
        const len = @max(digits.len, @as(usize, self.decimals) + 1);
        for (0..len) |i| {
            const after = len - i;
            if (i > 0 and after == self.decimals) {
                try w.writeAll(self.decimal_point);
            } else if (i > 0 and after > self.decimals and (after - self.decimals) % 3 == 0) {
                try w.writeAll(self.separator);
            }
            const pad = len - digits.len;
            try w.writeByte(if (i < pad) '0' else digits[i - pad]);
        }
        try w.writeAll(self.suffix);
    }

    /// The value as a fraction, 12.5 for 1250 with two decimals.
    pub fn toFloat(self: NumberInput) f64 {
        return @as(f64, @floatFromInt(self.value)) / std.math.pow(f64, 10, @floatFromInt(self.decimals));
    }

    /// A left press on an arrow steps, and so does the wheel. Returns
    /// whether the event was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *NumberInput, event: MouseEvent, area: Rect) bool {
        if (event.row != area.y or !area.contains(event.position())) return false;
        switch (event.action) {
            .scroll_up => self.increment(),
            .scroll_down => self.decrement(),
            .press => {
                if (event.button != .left) return false;
                var scratch: [128]u8 = undefined;
                if (!self.fitsArrows(self.shown(&scratch), area)) return false;
                if (event.col == area.right() - 2) {
                    self.increment();
                } else if (event.col == area.right() - 1) {
                    self.decrement();
                } else return false;
            },
            else => return false,
        }
        return true;
    }

    fn shown(self: NumberInput, scratch: []u8) []const u8 {
        var w: std.Io.Writer = .fixed(scratch);
        // Only a very long prefix or suffix is cut.
        self.format(&w) catch {};
        return w.buffered();
    }

    fn fitsArrows(self: NumberInput, number: []const u8, area: Rect) bool {
        return self.show_arrows and area.width >= text.width(number) -| text.width(self.suffix) +| 3;
    }

    pub fn render(self: NumberInput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = if (self.focused) self.focused_style else self.style;
        buf.fill(.init(area.x, area.y, area.width, 1), " ", st);

        var scratch: [128]u8 = undefined;
        const number = self.shown(&scratch);
        _ = buf.setString(area.x, area.y, number, area.width, st);

        // Arrows sit at the right edge and only when they fit.
        if (self.fitsArrows(number, area)) {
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

test "decimals, groups and a prefix" {
    var price: NumberInput = .{ .value = 1234567, .min = -9_999_999, .max = 9_999_999, .decimals = 2, .separator = ",", .prefix = "$", .show_arrows = false };
    const expectRender = @import("../testing.zig").expectRender;
    try expectRender(testing.allocator, 12, 1, price, "$12,345.67");
    price.value = -5;
    try expectRender(testing.allocator, 12, 1, price, "-$0.05");
    price.decimals = 0;
    price.value = 999;
    try expectRender(testing.allocator, 12, 1, price, "$999");
    price.value = 1000;
    try expectRender(testing.allocator, 12, 1, price, "$1,000");
    price.min = std.math.minInt(i64);
    price.setValue(std.math.minInt(i64));
    try expectRender(testing.allocator, 30, 1, price, "-$9,223,372,036,854,775,808");
    price.value = 1250;
    price.decimals = 2;
    try testing.expectEqual(12.5, price.toFloat());
}

test "clicking the arrows and turning the wheel step" {
    var n: NumberInput = .{ .value = 5 };
    const area: Rect = .init(0, 0, 8, 1);
    try testing.expect(n.handleMouse(.{ .col = 6, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(6, n.value);
    try testing.expect(n.handleMouse(.{ .col = 7, .row = 0, .button = .left, .action = .press }, area));
    try testing.expect(n.handleMouse(.{ .col = 1, .row = 0, .button = .none, .action = .scroll_down }, area));
    try testing.expectEqual(4, n.value);
    try testing.expect(!n.handleMouse(.{ .col = 1, .row = 0, .button = .left, .action = .press }, area));
}

test "the smallest number can change its sign" {
    var n: NumberInput = .{ .value = std.math.minInt(i64), .min = std.math.minInt(i64), .max = std.math.maxInt(i64), .focused = true };
    try testing.expect(n.handleKey(.{ .code = .{ .char = '-' } }));
    try testing.expectEqual(std.math.maxInt(i64), n.value);
}
