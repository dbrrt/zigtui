//! `PinInput`: a code with one box per character.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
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

pub const PinInput = struct {
    /// Characters in the code, at most `max_len`.
    length: usize = 6,
    bytes: [max_len]u8 = undefined,
    len: usize = 0,
    /// Take letters as well.
    letters: bool = false,
    /// Show dots.
    secret: bool = false,
    /// Leave a wider gap after every this many boxes, 0 for none.
    group: usize = 0,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},

    pub const max_len = 12;

    fn count(self: *const PinInput) usize {
        return @min(self.length, max_len);
    }

    pub fn text(self: *const PinInput) []const u8 {
        return self.bytes[0..self.len];
    }

    pub fn isComplete(self: *const PinInput) bool {
        return self.len >= self.count();
    }

    pub fn clear(self: *PinInput) void {
        self.len = 0;
    }

    fn put(self: *PinInput, c: u21) void {
        if (self.isComplete() or c >= 0x80) return;
        const byte: u8 = @intCast(c);
        if (!std.ascii.isDigit(byte) and !(self.letters and std.ascii.isAlphabetic(byte))) return;
        self.bytes[self.len] = byte;
        self.len += 1;
    }

    /// Fills in a pasted code, leaving out blanks and dashes.
    pub fn paste(self: *PinInput, content: []const u8) void {
        self.clear();
        for (content) |c| self.put(c);
    }

    /// Returns whether the key was consumed. Check `isComplete` after it.
    pub fn handleKey(self: *PinInput, key: Key) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        switch (key.code) {
            .char => |c| self.put(c),
            .backspace => self.len -|= 1,
            else => return false,
        }
        return true;
    }

    fn boxX(self: *const PinInput, i: usize) usize {
        return i * 4 + if (self.group > 0) i / self.group else 0;
    }

    pub fn width(self: *const PinInput) u16 {
        return if (self.count() == 0) 0 else @intCast(self.boxX(self.count() - 1) + 3);
    }

    pub fn cursorPosition(self: *const PinInput, area: Rect) ?geometry.Position {
        if (!self.focused or self.isComplete()) return null;
        const x = self.boxX(self.len) + 1;
        if (x >= area.width or area.height == 0) return null;
        return .{ .x = area.x + @as(u16, @intCast(x)), .y = area.y + @intFromBool(area.height >= 3) };
    }

    /// Boxes in 3 rows, or brackets when there are fewer.
    pub fn render(self: PinInput, area: Rect, buf: *Buffer) void {
        for (0..self.count()) |i| {
            const at = self.boxX(i);
            if (at + 3 > area.width or area.height == 0) return;
            const active = self.focused and i == @min(self.len, self.count() - 1);
            const line = if (active) self.focused_border_style else self.border_style;
            const x = area.x + @as(u16, @intCast(at));
            const tall = area.height >= 3;
            if (tall) {
                (Block{ .borders = self.borders, .style = line }).render(.init(x, area.y, 3, 3), buf);
            } else _ = buf.setString(x, area.y, "[ ]", 3, line);
            if (i >= self.len) continue;
            const symbol = if (self.secret) "•" else self.bytes[i..][0..1];
            _ = buf.setCell(x + 1, area.y + @intFromBool(tall), symbol, self.style);
        }
    }
};

test "a code is typed, pasted and shown" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var pin: PinInput = .{ .length = 4, .focused = true, .group = 2 };
    for ("1a2") |c| try testing.expect(pin.handleKey(.{ .code = .{ .char = c } }));
    try expectRender(testing.allocator, 16, 1, pin, "[1] [2]  [ ] [ ]");
    try testing.expectEqual(geometry.Position{ .x = 10, .y = 1 }, pin.cursorPosition(.init(0, 0, 16, 3)).?);
    _ = pin.handleKey(.{ .code = .backspace });
    try testing.expectEqualStrings("1", pin.text());
    pin.paste("12-34 56");
    try testing.expect(pin.isComplete());
    try testing.expectEqualStrings("1234", pin.text());
    pin.secret = true;
    try expectRender(testing.allocator, 8, 3, pin, "╭─╮ ╭─╮\n│•│ │•│\n╰─╯ ╰─╯");
    try testing.expect(!pin.handleKey(.{ .code = .enter }));
    try testing.expectEqual(16, pin.width());
    // A code that is longer than a new length takes nothing more.
    pin.length = 2;
    try testing.expect(pin.isComplete());
    _ = pin.handleKey(.{ .code = .{ .char = '5' } });
    try testing.expectEqualStrings("1234", pin.text());
}
