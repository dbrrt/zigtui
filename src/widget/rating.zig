//! `Rating`: a score in stars.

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

pub const Rating = struct {
    value: u8 = 0,
    max: u8 = 5,
    focused: bool = false,
    /// Only show it.
    read_only: bool = false,
    symbol: []const u8 = "★",
    empty_symbol: []const u8 = "☆",
    /// Shown after the stars.
    label: []const u8 = "",
    filled_style: Style = Style.default.withFg(.yellow),
    unfilled_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withBold(),
    label_style: Style = .{},

    /// Left and Right change it by one, a digit sets it, and Home and End go
    /// to the ends. Returns whether the key was consumed.
    pub fn handleKey(self: *Rating, key: Key) bool {
        if (!self.focused or self.read_only or key.mods.ctrl or key.mods.alt) return false;
        self.value = switch (key.code) {
            .left, .down => self.value -| 1,
            .right, .up => @min(self.value +| 1, self.max),
            .home => 0,
            .end => self.max,
            .char => |c| if (c >= '0' and c <= '9' and c - '0' <= self.max) @intCast(c - '0') else return false,
            else => return false,
        };
        return true;
    }

    /// A left press sets it, and one on the last star that is lit clears it.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *Rating, event: MouseEvent, area: Rect) bool {
        if (self.read_only or !event.isLeft(.press) or !area.contains(event.position()) or event.row != area.y) return false;
        const star = (event.col - area.x) / 2 + 1;
        if (star > self.max) return false;
        self.value = if (self.value == star) 0 else @intCast(star);
        return true;
    }

    pub fn render(self: Rating, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var x = area.x;
        for (0..self.max) |i| {
            const lit = i < self.value;
            var st = if (lit) self.filled_style else self.unfilled_style;
            if (self.focused) st = self.focused_style.over(st);
            const start = x;
            x = buf.setString(x, area.y, if (lit) self.symbol else self.empty_symbol, area.right() - x, st);
            x = @min(@max(x, start + 2), area.right());
        }
        _ = buf.setString(x, area.y, self.label, area.right() - x, self.label_style);
    }
};

test "a rating by key and by mouse" {
    const testing = std.testing;
    var rating: Rating = .{ .focused = true, .label = "good" };
    const area: Rect = .init(0, 0, 16, 1);
    _ = rating.handleKey(.{ .code = .{ .char = '3' } });
    _ = rating.handleKey(.{ .code = .right });
    try @import("../testing.zig").expectRender(testing.allocator, 16, 1, rating, "★ ★ ★ ★ ☆ good");
    try testing.expect(!rating.handleKey(.{ .code = .{ .char = '9' } }));
    try testing.expect(rating.handleMouse(.{ .col = 3, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(2, rating.value);
    _ = rating.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, area);
    try testing.expectEqual(0, rating.value);
    try testing.expect(!rating.handleMouse(.{ .col = 11, .row = 0, .button = .left, .action = .press }, area));
}
