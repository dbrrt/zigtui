//! `MaskedInput`: text that follows a pattern, such as a phone number.
//!
//! In the pattern `#` stands for a digit, `A` for a letter and `*` for
//! either. Everything else is there already:
//!
//! ```zig
//! phone: zui.MaskedInput = .{ .pattern = "(###) ###-####" },
//! address: zui.MaskedInput = .{ .pattern = "###.###.###.###" },
//! ```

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

pub const MaskedInput = struct {
    /// Up to `max_len` ASCII characters. The rest is ignored.
    pattern: []const u8,
    /// What is typed at each place of the pattern, or 0.
    typed: [max_len]u8 = @splat(0),
    /// A place in the pattern, or its end.
    cursor: usize = 0,
    focused: bool = false,
    /// Shown where something is missing.
    blank: []const u8 = "_",
    style: Style = .{},
    placeholder_style: Style = Style.default.withDim(),

    pub const max_len = 64;

    fn len(self: *const MaskedInput) usize {
        return @min(self.pattern.len, max_len);
    }

    fn isSlot(self: *const MaskedInput, i: usize) bool {
        return i < self.len() and (self.pattern[i] == '#' or self.pattern[i] == 'A' or self.pattern[i] == '*');
    }

    fn takes(self: *const MaskedInput, i: usize, c: u8) bool {
        return self.isSlot(i) and switch (self.pattern[i]) {
            '#' => std.ascii.isDigit(c),
            'A' => std.ascii.isAlphabetic(c),
            else => std.ascii.isAlphanumeric(c),
        };
    }

    /// Whether every place is filled.
    pub fn isComplete(self: *const MaskedInput) bool {
        for (0..self.len()) |i| if (self.isSlot(i) and self.typed[i] == 0) return false;
        return true;
    }

    /// What was typed, without the pattern. `out` needs `max_len` bytes.
    pub fn typedText(self: *const MaskedInput, out: []u8) []const u8 {
        return self.collect(out, false);
    }

    /// The text with its pattern, without the places left blank. This makes
    /// `10.0.0.1` of a pattern with room for more. `out` needs `max_len`
    /// bytes.
    pub fn value(self: *const MaskedInput, out: []u8) []const u8 {
        return self.collect(out, true);
    }

    fn collect(self: *const MaskedInput, out: []u8, literals: bool) []const u8 {
        var n: usize = 0;
        for (0..self.len()) |i| {
            const c = if (self.isSlot(i)) self.typed[i] else if (literals) self.pattern[i] else 0;
            if (c == 0 or n == out.len) continue;
            out[n] = c;
            n += 1;
        }
        return out[0..n];
    }

    pub fn clear(self: *MaskedInput) void {
        self.typed = @splat(0);
        self.cursor = 0;
    }

    /// Types one character. Returns whether it fits here. A character of the
    /// pattern, such as the dot of an address, goes on behind it.
    fn put(self: *MaskedInput, c: u8) bool {
        var i = self.cursor;
        while (i < self.len() and !self.isSlot(i)) : (i += 1) {
            if (self.pattern[i] == c) {
                self.cursor = i + 1;
                return true;
            }
        }
        if (self.takes(i, c)) {
            self.typed[i] = c;
            self.cursor = i + 1;
            return true;
        }
        const ahead = std.mem.indexOfScalarPos(u8, self.pattern[0..self.len()], @min(i, self.len()), c) orelse return false;
        if (self.isSlot(ahead)) return false;
        self.cursor = ahead + 1;
        return true;
    }

    /// Replaces the text, with or without the pattern in it.
    pub fn setText(self: *MaskedInput, content: []const u8) void {
        self.clear();
        self.paste(content);
    }

    /// Types what fits of a pasted text.
    pub fn paste(self: *MaskedInput, content: []const u8) void {
        for (content) |c| _ = self.put(c);
    }

    fn step(self: *const MaskedInput, back: bool) usize {
        var i = self.cursor;
        if (back) {
            while (i > 0) {
                i -= 1;
                if (self.isSlot(i)) return i;
            }
            return self.cursor;
        }
        while (i < self.len()) {
            i += 1;
            if (self.isSlot(i)) return i;
        }
        return self.len();
    }

    /// Returns whether the key was consumed. A character that does not fit
    /// is consumed too, and does nothing.
    pub fn handleKey(self: *MaskedInput, key: Key) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        switch (key.code) {
            .char => |c| _ = c < 0x80 and self.put(@intCast(c)),
            .left => self.cursor = self.step(true),
            .right => self.cursor = self.step(false),
            .home => self.cursor = 0,
            .end => self.cursor = self.len(),
            .backspace => {
                self.cursor = self.step(true);
                self.typed[@min(self.cursor, max_len - 1)] = 0;
            },
            .delete => {
                while (self.cursor < self.len() and !self.isSlot(self.cursor)) self.cursor += 1;
                if (self.cursor < self.len()) self.typed[self.cursor] = 0;
            },
            else => return false,
        }
        return true;
    }

    /// A left press moves the cursor. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *MaskedInput, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position()) or event.row != area.y) return false;
        self.cursor = @min(event.col - area.x, self.len());
        return true;
    }

    pub fn cursorPosition(self: *const MaskedInput, area: Rect) ?geometry.Position {
        if (!self.focused or area.isEmpty()) return null;
        var i = self.cursor;
        while (i < self.len() and !self.isSlot(i)) i += 1;
        return .{ .x = area.x + @as(u16, @intCast(@min(i, area.width - 1))), .y = area.y };
    }

    pub fn render(self: MaskedInput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        for (0..@min(self.len(), area.width)) |i| {
            const missing = self.isSlot(i) and self.typed[i] == 0;
            const symbol = if (missing) self.blank else if (self.isSlot(i)) self.typed[i..][0..1] else self.pattern[i..][0..1];
            _ = buf.setCell(area.x + @as(u16, @intCast(i)), area.y, symbol, if (missing) self.placeholder_style.over(self.style) else self.style);
        }
    }
};

test "typing into a pattern" {
    const testing = std.testing;
    var out: [MaskedInput.max_len]u8 = undefined;
    var phone: MaskedInput = .{ .pattern = "(###) ##-AA", .focused = true };
    for ("12x34") |c| try testing.expect(phone.handleKey(.{ .code = .{ .char = c } }));
    try @import("../testing.zig").expectRender(testing.allocator, 12, 1, phone, "(123) 4_-__");
    try testing.expectEqual(geometry.Position{ .x = 7, .y = 0 }, phone.cursorPosition(.init(0, 0, 12, 1)).?);
    try testing.expectEqualStrings("1234", phone.typedText(&out));
    _ = phone.handleKey(.{ .code = .backspace });
    _ = phone.handleKey(.{ .code = .backspace });
    try testing.expectEqualStrings("12", phone.typedText(&out));
    phone.setText("(987) 65-ab");
    try testing.expect(phone.isComplete());
    try testing.expectEqualStrings("(987) 65-ab", phone.value(&out));

    var address: MaskedInput = .{ .pattern = "###.###.###.###", .focused = true };
    address.paste("10.0.0.127");
    try testing.expectEqualStrings("10.0.0.127", address.value(&out));
    _ = address.handleKey(.{ .code = .home });
    _ = address.handleKey(.{ .code = .delete });
    try testing.expectEqualStrings("0.0.0.127", address.value(&out));
    var none: MaskedInput = .{ .pattern = "", .focused = true };
    for ([_]Key.Code{ .left, .right, .backspace, .delete, .end, .{ .char = '1' } }) |code| _ = none.handleKey(.{ .code = code });
}
