//! `TextInput`: a single-line editable field.
//!
//! Owns its text buffer. Feed it key events with `handleKey`; it reports
//! whether it consumed the key so the caller can fall through to its own
//! bindings. `cursorPosition` tells the runtime where to park the
//! terminal cursor.
//!
//! Shift with a moving key selects, as does dragging the mouse. Ctrl or Alt
//! with Left and Right goes by word. Ctrl-Z and Ctrl-Y undo and redo.
//! Ctrl-C and Ctrl-X keep the selection for Ctrl-V, and `takeCopied` hands
//! it to the terminal:
//!
//! ```zig
//! if (try self.name.handleKey(key)) {
//!     if (self.name.takeCopied()) |text| return .{ .copy = text };
//!     return .none;
//! }
//! ```

const std = @import("std");
const bidi = @import("../bidi.zig");
const buffer_mod = @import("../buffer.zig");
const edit = @import("../edit.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const txt = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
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
    /// Other end of the selection, or null for none.
    anchor: ?usize = null,
    selection_style: Style = Style.default.withReverse(),
    /// Earlier entries, oldest first. Up and Down go through them.
    entries: []const []const u8 = &.{},
    recalled: ?usize = null,
    /// What was typed before going to an earlier entry.
    draft: std.ArrayList(u8) = .empty,
    history: edit.History = .{},
    clipboard: std.ArrayList(u8) = .empty,
    copied: bool = false,
    dragging: bool = false,

    pub fn init(allocator: std.mem.Allocator) TextInput {
        return .{ .allocator = allocator };
    }

    /// A masked field for password entry.
    pub fn initPassword(allocator: std.mem.Allocator) TextInput {
        return .{ .allocator = allocator, .mask = '•' };
    }

    pub fn deinit(self: *TextInput) void {
        self.value.deinit(self.allocator);
        self.draft.deinit(self.allocator);
        self.clipboard.deinit(self.allocator);
        self.history.deinit(self.allocator);
        self.* = undefined;
    }

    pub fn text(self: *const TextInput) []const u8 {
        return self.value.items;
    }

    /// Replaces the text. This cannot be undone.
    pub fn setText(self: *TextInput, new_text: []const u8) !void {
        try self.value.ensureTotalCapacity(self.allocator, new_text.len);
        self.clear();
        self.value.appendSliceAssumeCapacity(new_text);
        self.cursor = self.value.items.len;
    }

    pub fn clear(self: *TextInput) void {
        self.value.clearRetainingCapacity();
        self.history.clear(self.allocator);
        self.cursor = 0;
        self.offset = 0;
        self.anchor = null;
        self.recalled = null;
    }

    /// The selected text, empty when nothing is selected.
    pub fn selected(self: *const TextInput) []const u8 {
        const range = edit.selection(self) orelse return "";
        return self.value.items[range.start..range.end];
    }

    pub fn selectAll(self: *TextInput) void {
        self.anchor = 0;
        self.cursor = self.value.items.len;
    }

    /// Text that was just copied or cut, once. Valid until the next key.
    pub fn takeCopied(self: *TextInput) ?[]const u8 {
        defer self.copied = false;
        return if (self.copied) self.clipboard.items else null;
    }

    /// Inserts text from a `.paste` event. Line breaks become spaces, and
    /// what goes over `max_len` is left out.
    pub fn paste(self: *TextInput, pasted: []const u8) !void {
        const line = try self.allocator.dupe(u8, pasted);
        defer self.allocator.free(line);
        std.mem.replaceScalar(u8, line, '\n', ' ');
        std.mem.replaceScalar(u8, line, '\t', ' ');
        var fits = line;
        if (self.max_len) |limit| {
            const room = limit -| (self.value.items.len - self.selected().len);
            if (fits.len > room) fits = fits[0..clusterStart(fits, room)];
        }
        self.history.sealed = true;
        if (fits.len > 0) try edit.insert(self, fits);
        self.history.sealed = true;
    }

    /// The last cluster boundary at or before `index`.
    fn clusterStart(bytes: []const u8, index: usize) usize {
        var end: usize = 0;
        var it = txt.graphemes(bytes);
        while (it.next()) |g| {
            if (g.offset + g.bytes.len > index) break;
            end = g.offset + g.bytes.len;
        }
        return end;
    }

    /// Handles one key. Returns true if the key was consumed, so callers
    /// can pass unhandled keys (Enter, Tab, Escape) to their own logic.
    pub fn handleKey(self: *TextInput, key: Key) !bool {
        if (!self.focused) return false;
        self.copied = false;

        switch (key.code) {
            .char => |cp| if (!key.mods.ctrl and !key.mods.alt) {
                var encoded: [4]u8 = undefined;
                const n = std.unicode.utf8Encode(cp, &encoded) catch return false;
                if (self.max_len) |limit| {
                    if (self.value.items.len - self.selected().len + n > limit) return true;
                }
                try edit.insert(self, encoded[0..n]);
                return true;
            },
            .up => return self.recall(true),
            .down => return self.recall(false),
            else => {},
        }
        if (key.matches('v', .{ .ctrl = true })) {
            // `paste` may not read from the list it could be growing.
            if (self.clipboard.items.len == 0) return false;
            try self.paste(self.clipboard.items);
            return true;
        }
        const consumed = try edit.handleKey(self, key, self.mask != null);
        self.copied = consumed and key.mods.ctrl and key.code == .char and
            (key.code.char == 'c' or key.code.char == 'x');
        return consumed;
    }

    fn recall(self: *TextInput, back: bool) !bool {
        if (self.entries.len == 0) return false;
        const at = @min(self.recalled orelse self.entries.len, self.entries.len);
        if (back) {
            if (at == 0) return true;
            if (at == self.entries.len) {
                self.draft.clearRetainingCapacity();
                try self.draft.appendSlice(self.allocator, self.value.items);
            }
            try self.setText(self.entries[at - 1]);
            self.recalled = at - 1;
        } else {
            if (at == self.entries.len) return true;
            const last = at + 1 == self.entries.len;
            try self.setText(if (last) self.draft.items else self.entries[at + 1]);
            self.recalled = if (last) null else at + 1;
        }
        return true;
    }

    /// A left press moves the cursor, a drag selects, and a double click
    /// selects a word. Returns whether the event was consumed. `area` is the
    /// one passed to `render`.
    pub fn handleMouse(self: *TextInput, event: MouseEvent, area: Rect) bool {
        if (event.isLeft(.press) and area.contains(event.position())) {
            if (event.clicks < 2) {
                edit.moveTo(self, self.indexAt(area, event.col), event.mods.shift);
            } else if (self.mask == null) {
                edit.selectWord(self, self.indexAt(area, event.col));
            } else self.selectAll(); // where words end is a secret too
            self.dragging = true;
            return true;
        }
        if (!self.dragging) return false;
        if (event.isLeft(.drag)) {
            edit.moveTo(self, self.indexAt(area, event.col), true);
            return true;
        }
        self.dragging = false;
        return event.isLeft(.release);
    }

    fn indexAt(self: *const TextInput, area: Rect, x: u16) usize {
        // Dragging past the left edge scrolls back one column at a time.
        if (x < area.x) return txt.prevBoundary(self.value.items, self.cursor);
        const target = self.offset +| self.orderedColumn(area.width, x - area.x, .stored);
        var col: u16 = 0;
        var it = txt.graphemes(self.value.items);
        while (it.next()) |g| {
            col +|= if (self.mask) |mask| txt.charWidth(mask) else g.width;
            if (col > target) return g.offset;
        }
        return self.value.items.len;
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
        const col = self.orderedColumn(area.width, self.cursorColumn() -| self.offset, .shown);
        return .{
            .x = area.x + @min(col, area.width -| 1),
            .y = area.y,
        };
    }

    /// Where a column of the text in the order it is stored in is shown, or
    /// the other way round. The two differ in right-to-left text.
    fn orderedColumn(self: *const TextInput, width: u16, col: u16, to: edit.Order) u16 {
        if (self.mask != null or !bidi.hasRtl(self.value.items)) return col;
        var storage: edit.RowStorage = undefined;
        var row = edit.rowBuffer(&storage, width) orelse return col;
        self.renderStored(row.area, &row);
        return edit.orderedColumn(&row, bidi.directionOf(self.value.items), col, to);
    }

    pub fn render(self: TextInput, area: Rect, buf: *Buffer) void {
        self.renderStored(area, buf);
        if (self.mask == null and bidi.hasRtl(self.value.items))
            buf.orderLine(area.x, area.y, area.width, bidi.directionOf(self.value.items));
    }

    fn renderStored(self: *const TextInput, area: Rect, buf: *Buffer) void {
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
        const range = if (self.focused) edit.selection(self) else null;
        var col: u16 = 0;
        var x = area.x;
        var it = txt.graphemes(self.value.items);
        while (it.next()) |c| {
            const in_selection = if (range) |r| c.offset >= r.start and c.offset < r.end else false;
            const st = if (in_selection) self.selection_style.over(self.style) else self.style;
            const w: u16 = if (self.mask) |m| txt.charWidth(m) else c.width;
            if (w == 0) continue;
            if (col + w <= self.offset) {
                col += w;
                continue;
            }
            if (x >= area.right()) break;
            if (w == 2 and x + 1 >= area.right()) break;
            x += buf.setCell(x, area.y, if (mask_slice.len > 0) mask_slice else c.bytes, st);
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

const ctrl: Key.Mods = .{ .ctrl = true };
const shift: Key.Mods = .{ .shift = true };

test "selecting, copying and typing over" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    try input.setText("one two");
    for (0..3) |_| _ = try input.handleKey(.{ .code = .left, .mods = shift });
    try testing.expectEqualStrings("two", input.selected());
    try testing.expect(try input.handleKey(.{ .code = .{ .char = 'c' }, .mods = ctrl }));
    try testing.expectEqualStrings("two", input.takeCopied().?);
    try testing.expectEqual(null, input.takeCopied());

    _ = try input.handleKey(charKey('X'));
    try testing.expectEqualStrings("one X", input.text());
    try testing.expect(try input.handleKey(.{ .code = .{ .char = 'v' }, .mods = ctrl }));
    try testing.expectEqualStrings("one Xtwo", input.text());
    // Nothing selected, so the app may use it to quit.
    try testing.expect(!try input.handleKey(.{ .code = .{ .char = 'c' }, .mods = ctrl }));

    _ = try input.handleKey(.{ .code = .left, .mods = ctrl });
    try testing.expectEqual(4, input.cursor);
    _ = try input.handleKey(.{ .code = .delete, .mods = ctrl });
    try testing.expectEqualStrings("one ", input.text());
}

test "undo goes word by word and redo comes back" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    const undo: Key = .{ .code = .{ .char = 'z' }, .mods = ctrl };
    const redo: Key = .{ .code = .{ .char = 'y' }, .mods = ctrl };
    for ("ab cd") |c| _ = try input.handleKey(charKey(c));
    _ = try input.handleKey(.{ .code = .backspace });
    _ = try input.handleKey(undo);
    try testing.expectEqualStrings("ab cd", input.text());
    _ = try input.handleKey(undo);
    try testing.expectEqualStrings("ab ", input.text());
    _ = try input.handleKey(undo);
    _ = try input.handleKey(undo);
    try testing.expectEqualStrings("", input.text());
    for (0..4) |_| _ = try input.handleKey(redo);
    try testing.expectEqualStrings("ab c", input.text());
    try testing.expectEqual(4, input.cursor);
}

test "a pasted text loses its line breaks and stops at max_len" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    input.max_len = 6;
    try input.setText("[]");
    input.cursor = 1;
    try input.paste("a\nbéé");
    // The second é would not fit whole.
    try testing.expectEqualStrings("[a b]", input.text()[0..5]);
    try testing.expectEqual(5, input.text().len);
}

test "up and down go through earlier entries and back to the draft" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    try testing.expect(!try input.handleKey(.{ .code = .up }));
    input.entries = &.{ "first", "second" };
    try input.setText("dra");
    _ = try input.handleKey(.{ .code = .up });
    try testing.expectEqualStrings("second", input.text());
    _ = try input.handleKey(.{ .code = .up });
    _ = try input.handleKey(.{ .code = .up });
    try testing.expectEqualStrings("first", input.text());
    _ = try input.handleKey(.{ .code = .down });
    _ = try input.handleKey(.{ .code = .down });
    try testing.expectEqualStrings("dra", input.text());
}

test "a password is never copied" {
    var input = TextInput.initPassword(testing.allocator);
    defer input.deinit();
    try input.setText("hunter2");
    input.selectAll();
    try testing.expect(!try input.handleKey(.{ .code = .{ .char = 'c' }, .mods = ctrl }));
    try testing.expect(!try input.handleKey(.{ .code = .{ .char = 'x' }, .mods = ctrl }));
    try testing.expectEqualStrings("hunter2", input.text());
}

test "dragging selects, on wide characters too" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    try input.setText("a世b");
    const area: Rect = .init(2, 0, 10, 1);
    var event: MouseEvent = .{ .col = 3, .row = 0, .button = .left, .action = .press };
    try testing.expect(input.handleMouse(event, area));
    event = .{ .col = 40, .row = 7, .button = .left, .action = .drag };
    try testing.expect(input.handleMouse(event, area));
    try testing.expectEqualStrings("世b", input.selected());

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    input.render(area, &buf);
    try testing.expect(!buf.getCell(2, 0).style.mods.reverse);
    try testing.expect(buf.getCell(3, 0).style.mods.reverse);
    event.action = .release;
    try testing.expect(input.handleMouse(event, area));
    try testing.expect(!input.handleMouse(event, area));
}

test "a double click selects a word" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    try input.setText("one, zwei_2 é世");
    const area: Rect = .init(0, 0, 20, 1);
    const cases = [_]struct { u16, []const u8 }{
        .{ 1, "one" },    .{ 3, "," }, .{ 4, " " },
        .{ 7, "zwei_2" },
        .{ 13, "é世" },
        .{ 19, "é世" },
    };
    for (cases) |case| {
        const press: MouseEvent = .{ .col = case[0], .row = 0, .button = .left, .action = .press, .clicks = 2 };
        try testing.expect(input.handleMouse(press, area));
        try testing.expectEqualStrings(case[1], input.selected());
    }
    input.mask = '*';
    _ = input.handleMouse(.{ .col = 1, .row = 0, .button = .left, .action = .press, .clicks = 2 }, area);
    try testing.expectEqualStrings(input.text(), input.selected());
    try input.setText("");
    _ = input.handleMouse(.{ .col = 1, .row = 0, .button = .left, .action = .press, .clicks = 2 }, area);
    try testing.expectEqualStrings("", input.selected());
}

test "the cursor goes through right-to-left text as it is shown" {
    var input = TextInput.init(testing.allocator);
    defer input.deinit();
    // Shown as "ab ", bet, alef, " c".
    try input.setText("ab \u{5d0}\u{5d1} c");
    const area: Rect = .init(0, 0, 10, 1);
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    input.render(area, &buf);
    try testing.expectEqualStrings("\u{5d1}", buf.getCell(3, 0).bytes());
    try testing.expectEqual(7, input.cursorPosition(area).?.x);
    for (0..7) |i| {
        _ = try input.handleKey(.{ .code = .left });
        try testing.expectEqual(6 - i, input.cursorPosition(area).?.x);
    }
    // A press lands on the letter that is there.
    _ = input.handleMouse(.{ .col = 3, .row = 0, .button = .left, .action = .press }, area);
    try testing.expectEqual(5, input.cursor);

    // Text that starts right to left goes to the right edge.
    try input.setText("\u{5d0}\u{5d1}");
    buf.reset();
    input.render(area, &buf);
    try testing.expectEqualStrings("\u{5d0}", buf.getCell(9, 0).bytes());
    try testing.expectEqual(7, input.cursorPosition(area).?.x);
    _ = try input.handleKey(.{ .code = .right });
    try testing.expectEqual(2, input.cursor);
    try testing.expectEqual(8, input.cursorPosition(area).?.x);
}
