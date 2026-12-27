//! `TextInput`: a single-line editable field.
//!
//! Owns its text buffer. Feed it key events with `handleKey`; it reports
//! whether it consumed the key so the caller can fall through to its own
//! bindings. `cursorPosition` tells the runtime where to park the
//! terminal cursor.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const txt = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const Position = geometry.Position;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const TextInput = struct {
    value: std.ArrayList(u8) = .empty,
    allocator: std.mem.Allocator,
    /// Cursor as a byte offset into `value`; always on a codepoint
    /// boundary.
    cursor: usize = 0,
    /// Horizontal scroll offset in columns, for values wider than the field.
    offset: u16 = 0,
    placeholder: []const u8 = "",
    style: Style = .{},
    placeholder_style: Style = Style.default.withDim(),
    /// Only a focused input handles keys and shows a cursor.
    focused: bool = true,
    /// Renders every character as `mask` when set, for password entry.
    /// `initPassword` sets a sensible default.
    mask: ?u21 = null,
    /// Rejects insertions beyond this many bytes when set.
    max_len: ?usize = null,

    pub fn init(allocator: std.mem.Allocator) TextInput {
        return .{ .allocator = allocator };
    }

    /// A masked field for password entry.
    pub fn initPassword(allocator: std.mem.Allocator) TextInput {
        return .{ .allocator = allocator, .mask = '•' };
    }

    pub fn deinit(self: *TextInput) void {
        self.value.deinit(self.allocator);
        self.* = undefined;
    }

    pub fn text(self: *const TextInput) []const u8 {
        return self.value.items;
    }

    pub fn setText(self: *TextInput, new_text: []const u8) !void {
        self.value.clearRetainingCapacity();
        try self.value.appendSlice(self.allocator, new_text);
        self.cursor = self.value.items.len;
    }

    pub fn clear(self: *TextInput) void {
        self.value.clearRetainingCapacity();
        self.cursor = 0;
        self.offset = 0;
    }

    /// Handles one key. Returns true if the key was consumed, so callers
    /// can pass unhandled keys (Enter, Tab, Escape) to their own logic.
    pub fn handleKey(self: *TextInput, key: Key) !bool {
        if (!self.focused) return false;

        switch (key.code) {
            .char => |cp| {
                // Ctrl-chords are editing commands, not text.
                if (key.mods.ctrl) return switch (cp) {
                    'a' => {
                        self.cursor = 0;
                        return true;
                    },
                    'e' => {
                        self.cursor = self.value.items.len;
                        return true;
                    },
                    'u' => {
                        // Delete to start of line.
                        self.value.replaceRangeAssumeCapacity(0, self.cursor, "");
                        self.cursor = 0;
                        return true;
                    },
                    'k' => {
                        self.value.shrinkRetainingCapacity(self.cursor);
                        return true;
                    },
                    'w' => {
                        self.deleteWordBefore();
                        return true;
                    },
                    else => false,
                };
                if (key.mods.alt) return false;

                var encoded: [4]u8 = undefined;
                const n = std.unicode.utf8Encode(cp, &encoded) catch return false;
                if (self.max_len) |limit| {
                    if (self.value.items.len + n > limit) return true;
                }
                try self.value.insertSlice(self.allocator, self.cursor, encoded[0..n]);
                self.cursor += n;
                return true;
            },
            .backspace => {
                if (self.cursor == 0) return true;
                const prev = txt.prevBoundary(self.value.items, self.cursor);
                self.value.replaceRangeAssumeCapacity(prev, self.cursor - prev, "");
                self.cursor = prev;
                return true;
            },
            .delete => {
                if (self.cursor >= self.value.items.len) return true;
                const next = txt.nextBoundary(self.value.items, self.cursor);
                self.value.replaceRangeAssumeCapacity(self.cursor, next - self.cursor, "");
                return true;
            },
            .left => {
                self.cursor = txt.prevBoundary(self.value.items, self.cursor);
                return true;
            },
            .right => {
                self.cursor = txt.nextBoundary(self.value.items, self.cursor);
                return true;
            },
            .home => {
                self.cursor = 0;
                return true;
            },
            .end => {
                self.cursor = self.value.items.len;
                return true;
            },
            else => return false,
        }
    }

    fn deleteWordBefore(self: *TextInput) void {
        var i = self.cursor;
        while (i > 0 and self.value.items[i - 1] == ' ') i -= 1;
        while (i > 0 and self.value.items[i - 1] != ' ') i -= 1;
        self.value.replaceRangeAssumeCapacity(i, self.cursor - i, "");
        self.cursor = i;
    }

    /// Columns from the start of the value to the cursor. A masked
    /// field renders one mask glyph per character, so its column count
    /// follows the mask's width rather than the real characters'.
    fn cursorColumn(self: *const TextInput) u16 {
        const upto = self.value.items[0..self.cursor];
        const mask = self.mask orelse return txt.width(upto);
        const mask_width: u16 = txt.charWidth(mask);
        var cols: u16 = 0;
        var it = txt.graphemes(upto);
        while (it.next()) |_| cols +|= mask_width;
        return cols;
    }

    /// Scrolls so the cursor is visible in a field `width` columns wide.
    /// Call before `render` and before `cursorPosition`.
    pub fn scrollToCursor(self: *TextInput, width: u16) void {
        if (width == 0) return;
        const col = self.cursorColumn();
        if (col < self.offset) {
            self.offset = col;
        } else if (col >= self.offset + width) {
            self.offset = col - width + 1;
        }
    }

    /// Where the terminal cursor belongs, given the field's area.
    /// Returns null when unfocused. Pass this to `Frame.setCursor`.
    pub fn cursorPosition(self: *const TextInput, area: Rect) ?Position {
        if (!self.focused or area.isEmpty()) return null;
        const col = self.cursorColumn() -| self.offset;
        return .{
            .x = area.x + @min(col, area.width -| 1),
            .y = area.y,
        };
    }

    pub fn render(self: TextInput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        if (self.value.items.len == 0 and self.placeholder.len > 0) {
            _ = buf.setString(area.x, area.y, self.placeholder, area.width, self.placeholder_style);
            return;
        }

        buf.fill(.init(area.x, area.y, area.width, 1), " ", self.style);

        // A masked glyph replaces each character, so widths come from
        // the mask rather than from the underlying text.
        var mask_bytes: [4]u8 = undefined;
        var mask_slice: []const u8 = &.{};
        if (self.mask) |m| {
            const n = std.unicode.utf8Encode(m, &mask_bytes) catch 0;
            mask_slice = mask_bytes[0..n];
        }

        // Walk characters, skipping those scrolled off to the left.
        var col: u16 = 0;
        var x = area.x;
        var it = txt.graphemes(self.value.items);
        while (it.next()) |c| {
            const w: u16 = if (self.mask) |m| txt.charWidth(m) else c.width;
            if (w == 0) continue;
            if (col + w <= self.offset) {
                col += w;
                continue;
            }
            if (x >= area.right()) break;
            if (w == 2 and x + 1 >= area.right()) break;
            x += buf.setCell(x, area.y, if (mask_slice.len > 0) mask_slice else c.bytes, self.style);
            col += w;
        }
    }
};

const testing = std.testing;

fn charKey(c: u21) Key {
    return .{ .code = .{ .char = c } };
}

test "typing inserts at the cursor" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();

    for ("abc") |c| _ = try input.handleKey(charKey(c));
    try testing.expectEqualStrings("abc", input.text());

    _ = try input.handleKey(.{ .code = .left });
    _ = try input.handleKey(charKey('X'));
    try testing.expectEqualStrings("abXc", input.text());
}

test "backspace and delete respect utf8 boundaries" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();

    try input.setText("aé");
    _ = try input.handleKey(.{ .code = .backspace });
    // The whole two-byte codepoint goes, not just its trailing byte.
    try testing.expectEqualStrings("a", input.text());

    try input.setText("éb");
    input.cursor = 0;
    _ = try input.handleKey(.{ .code = .delete });
    try testing.expectEqualStrings("b", input.text());
}

test "home, end and ctrl chords move and cut" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();

    try input.setText("hello world");
    _ = try input.handleKey(.{ .code = .{ .char = 'w' }, .mods = .{ .ctrl = true } });
    try testing.expectEqualStrings("hello ", input.text());

    _ = try input.handleKey(.{ .code = .{ .char = 'u' }, .mods = .{ .ctrl = true } });
    try testing.expectEqualStrings("", input.text());
}

test "unhandled keys are reported so callers can bind them" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();

    try testing.expect(!try input.handleKey(.{ .code = .enter }));
    try testing.expect(!try input.handleKey(.{ .code = .escape }));
    try testing.expect(try input.handleKey(charKey('a')));
}

test "an unfocused input ignores keys and hides the cursor" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    input.focused = false;

    try testing.expect(!try input.handleKey(charKey('a')));
    try testing.expectEqualStrings("", input.text());
    try testing.expect(input.cursorPosition(.init(0, 0, 10, 1)) == null);
}

test "max_len rejects further insertions" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    input.max_len = 3;

    for ("abcdef") |c| _ = try input.handleKey(charKey(c));
    try testing.expectEqualStrings("abc", input.text());
}

test "long values scroll to keep the cursor visible" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();

    try input.setText("abcdefghij");
    input.scrollToCursor(5);
    // Cursor sits at column 10; a 5-wide field shows columns 6..10.
    try testing.expectEqual(@as(u16, 6), input.offset);

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 5, 1));
    defer buf.deinit();
    input.render(buf.area, &buf);
    try testing.expectEqualStrings("g", buf.getCell(0, 0).bytes());

    const pos = input.cursorPosition(buf.area).?;
    try testing.expectEqual(@as(u16, 4), pos.x);
}

test "placeholder shows only while empty" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    input.placeholder = "type...";

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    input.render(buf.area, &buf);
    try testing.expectEqualStrings("t", buf.getCell(0, 0).bytes());
    try testing.expect(buf.getCell(0, 0).style.mods.dim);

    _ = try input.handleKey(charKey('x'));
    buf.reset();
    input.render(buf.area, &buf);
    try testing.expectEqualStrings("x", buf.getCell(0, 0).bytes());
    try testing.expect(!buf.getCell(0, 0).style.mods.dim);
}

test "mask hides the value" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    input.mask = '*';
    try input.setText("pw");

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 5, 1));
    defer buf.deinit();
    input.render(buf.area, &buf);
    try testing.expectEqualStrings("*", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("*", buf.getCell(1, 0).bytes());
}

test "a password field masks its value but keeps the real text" {
    var input = TextInput.initPassword(testing.allocator);
    defer input.deinit();
    try input.setText("hunter2");

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();
    input.render(buf.area, &buf);

    try testing.expectEqualStrings("\u{2022}", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("\u{2022}", buf.getCell(6, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(7, 0).bytes());
    // The value itself is untouched, so it can still be submitted.
    try testing.expectEqualStrings("hunter2", input.text());
}

test "the cursor tracks mask width, not character width" {
    var input = TextInput.initPassword(testing.allocator);
    defer input.deinit();
    // Two wide characters would be four columns unmasked, but the mask
    // renders one column each.
    try input.setText("\u{4e16}\u{754c}");

    const pos = input.cursorPosition(.init(0, 0, 10, 1)).?;
    try testing.expectEqual(@as(u16, 2), pos.x);
}
