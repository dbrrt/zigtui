//! `TextArea`: a multi-line editable field.
//!
//! Like `TextInput` it owns its text and reports which keys it consumed,
//! but it navigates across lines and scrolls vertically.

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

pub const TextArea = struct {
    value: std.ArrayList(u8) = .empty,
    allocator: std.mem.Allocator,
    /// Cursor as a byte offset into `value`, always on a codepoint
    /// boundary.
    cursor: usize = 0,
    /// First visible line.
    scroll: u16 = 0,
    placeholder: []const u8 = "",
    style: Style = .{},
    placeholder_style: Style = Style.default.withDim(),
    focused: bool = true,
    /// Enter inserts a newline when true; when false it is left for the
    /// caller, which is what you want for a submit-on-enter form.
    accepts_newlines: bool = true,

    pub fn init(allocator: std.mem.Allocator) TextArea {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *TextArea) void {
        self.value.deinit(self.allocator);
        self.* = undefined;
    }

    pub fn text(self: *const TextArea) []const u8 {
        return self.value.items;
    }

    pub fn setText(self: *TextArea, new_text: []const u8) !void {
        self.value.clearRetainingCapacity();
        try self.value.appendSlice(self.allocator, new_text);
        self.cursor = self.value.items.len;
    }

    pub fn clear(self: *TextArea) void {
        self.value.clearRetainingCapacity();
        self.cursor = 0;
        self.scroll = 0;
    }

    /// Number of lines in the value; always at least one.
    pub fn lineCount(self: *const TextArea) u16 {
        var n: u16 = 1;
        for (self.value.items) |c| {
            if (c == '\n') n +|= 1;
        }
        return n;
    }

    /// Byte range of the line containing `index`.
    fn lineBounds(self: *const TextArea, index: usize) struct { start: usize, end: usize } {
        const items = self.value.items;
        const start = if (std.mem.lastIndexOfScalar(u8, items[0..index], '\n')) |nl|
            nl + 1
        else
            0;
        const end = if (std.mem.indexOfScalar(u8, items[index..], '\n')) |nl|
            index + nl
        else
            items.len;
        return .{ .start = start, .end = end };
    }

    /// Cursor position as a (line, column) pair, both zero-based. The
    /// column is measured in display columns, not bytes.
    pub fn cursorRowCol(self: *const TextArea) struct { row: u16, col: u16 } {
        var row: u16 = 0;
        for (self.value.items[0..self.cursor]) |c| {
            if (c == '\n') row +|= 1;
        }
        const bounds = self.lineBounds(self.cursor);
        return .{
            .row = row,
            .col = txt.width(self.value.items[bounds.start..self.cursor]),
        };
    }

    /// Handles one key, returning whether it was consumed.
    pub fn handleKey(self: *TextArea, key: Key) !bool {
        if (!self.focused) return false;

        switch (key.code) {
            .char => |cp| {
                if (key.mods.ctrl) return switch (cp) {
                    'a' => {
                        self.cursor = self.lineBounds(self.cursor).start;
                        return true;
                    },
                    'e' => {
                        self.cursor = self.lineBounds(self.cursor).end;
                        return true;
                    },
                    'k' => {
                        const b = self.lineBounds(self.cursor);
                        self.value.replaceRangeAssumeCapacity(self.cursor, b.end - self.cursor, "");
                        return true;
                    },
                    else => false,
                };
                if (key.mods.alt) return false;

                var encoded: [4]u8 = undefined;
                const n = std.unicode.utf8Encode(cp, &encoded) catch return false;
                try self.value.insertSlice(self.allocator, self.cursor, encoded[0..n]);
                self.cursor += n;
                return true;
            },
            .enter => {
                if (!self.accepts_newlines) return false;
                try self.value.insertSlice(self.allocator, self.cursor, "\n");
                self.cursor += 1;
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
            .up => {
                self.moveVertically(-1);
                return true;
            },
            .down => {
                self.moveVertically(1);
                return true;
            },
            .home => {
                self.cursor = self.lineBounds(self.cursor).start;
                return true;
            },
            .end => {
                self.cursor = self.lineBounds(self.cursor).end;
                return true;
            },
            else => return false,
        }
    }

    /// Moves the cursor one line up or down, keeping the column where
    /// possible and clamping to the target line's length.
    fn moveVertically(self: *TextArea, delta: i2) void {
        const items = self.value.items;
        const here = self.lineBounds(self.cursor);
        const want_col = txt.width(items[here.start..self.cursor]);

        var target_start: usize = undefined;
        var target_end: usize = undefined;
        if (delta < 0) {
            if (here.start == 0) return; // already on the first line
            const prev = self.lineBounds(here.start - 1);
            target_start = prev.start;
            target_end = prev.end;
        } else {
            if (here.end >= items.len) return; // already on the last line
            const next = self.lineBounds(here.end + 1);
            target_start = next.start;
            target_end = next.end;
        }

        // Walk the target line until the column matches or it runs out.
        var col: u16 = 0;
        var i = target_start;
        var it = txt.codepoints(items[target_start..target_end]);
        while (it.next()) |c| {
            if (col >= want_col) break;
            col += txt.charWidth(c.cp);
            i = target_start + c.offset + c.bytes.len;
        }
        self.cursor = i;
    }

    /// Scrolls so the cursor line is visible in a field `height` rows tall.
    pub fn scrollToCursor(self: *TextArea, height: u16) void {
        if (height == 0) return;
        const row = self.cursorRowCol().row;
        if (row < self.scroll) {
            self.scroll = row;
        } else if (row >= self.scroll + height) {
            self.scroll = row - height + 1;
        }
    }

    /// Where the terminal cursor belongs. Returns null when unfocused or
    /// when the cursor has scrolled out of view.
    pub fn cursorPosition(self: *const TextArea, area: Rect) ?Position {
        if (!self.focused or area.isEmpty()) return null;
        const rc = self.cursorRowCol();
        if (rc.row < self.scroll) return null;
        const y = rc.row - self.scroll;
        if (y >= area.height) return null;
        return .{
            .x = area.x + @min(rc.col, area.width -| 1),
            .y = area.y + y,
        };
    }

    pub fn render(self: TextArea, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        if (self.value.items.len == 0 and self.placeholder.len > 0) {
            _ = buf.setString(area.x, area.y, self.placeholder, area.width, self.placeholder_style);
            return;
        }

        var y = area.y;
        var skipped: u16 = 0;
        var it = std.mem.splitScalar(u8, self.value.items, '\n');
        while (it.next()) |line| {
            if (skipped < self.scroll) {
                skipped += 1;
                continue;
            }
            if (y >= area.bottom()) break;
            _ = buf.setString(area.x, y, txt.truncate(line, area.width), area.width, self.style);
            y += 1;
        }
    }
};

const testing = std.testing;

fn charKey(c: u21) Key {
    return .{ .code = .{ .char = c } };
}

test "enter inserts a newline" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();

    _ = try area.handleKey(charKey('a'));
    _ = try area.handleKey(.{ .code = .enter });
    _ = try area.handleKey(charKey('b'));

    try testing.expectEqualStrings("a\nb", area.text());
    try testing.expectEqual(@as(u16, 2), area.lineCount());
}

test "enter is left to the caller when newlines are off" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    area.accepts_newlines = false;

    try testing.expect(!try area.handleKey(.{ .code = .enter }));
    try testing.expectEqualStrings("", area.text());
}

test "up and down keep the column where they can" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();

    try area.setText("hello\nhi\nworld");
    // Cursor is at the end of "world", column 5.
    _ = try area.handleKey(.{ .code = .up });
    // "hi" is only two columns, so the cursor clamps to its end.
    var rc = area.cursorRowCol();
    try testing.expectEqual(@as(u16, 1), rc.row);
    try testing.expectEqual(@as(u16, 2), rc.col);

    _ = try area.handleKey(.{ .code = .up });
    rc = area.cursorRowCol();
    try testing.expectEqual(@as(u16, 0), rc.row);
    try testing.expectEqual(@as(u16, 2), rc.col);
}

test "up on the first line and down on the last do nothing" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();

    try area.setText("only");
    area.cursor = 2;
    _ = try area.handleKey(.{ .code = .up });
    try testing.expectEqual(@as(usize, 2), area.cursor);
    _ = try area.handleKey(.{ .code = .down });
    try testing.expectEqual(@as(usize, 2), area.cursor);
}

test "home and end move within the current line only" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();

    try area.setText("ab\ncdef");
    area.cursor = 5; // inside "cdef"
    _ = try area.handleKey(.{ .code = .home });
    try testing.expectEqual(@as(usize, 3), area.cursor);
    _ = try area.handleKey(.{ .code = .end });
    try testing.expectEqual(@as(usize, 7), area.cursor);
}

test "backspace joins lines" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();

    try area.setText("a\nb");
    area.cursor = 2; // just after the newline
    _ = try area.handleKey(.{ .code = .backspace });
    try testing.expectEqualStrings("ab", area.text());
    try testing.expectEqual(@as(u16, 1), area.lineCount());
}

test "rendering scrolls to the cursor line" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();

    try area.setText("l1\nl2\nl3\nl4");
    area.scrollToCursor(2);
    // Cursor is on line 3 (zero-based), so lines 2 and 3 are shown.
    try testing.expectEqual(@as(u16, 2), area.scroll);

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 6, 2));
    defer buf.deinit();
    area.render(buf.area, &buf);

    try testing.expectEqualStrings("3", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings("4", buf.getCell(1, 1).bytes());

    const pos = area.cursorPosition(buf.area).?;
    try testing.expectEqual(@as(u16, 2), pos.x);
    try testing.expectEqual(@as(u16, 1), pos.y);
}

test "the cursor is hidden when scrolled out of view" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();

    try area.setText("a\nb\nc");
    area.cursor = 0; // first line
    area.scroll = 2; // showing the third
    try testing.expect(area.cursorPosition(.init(0, 0, 4, 1)) == null);
}

test "placeholder shows only while empty" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    area.placeholder = "notes...";

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 2));
    defer buf.deinit();
    area.render(buf.area, &buf);
    try testing.expect(buf.getCell(0, 0).style.mods.dim);

    _ = try area.handleKey(charKey('x'));
    buf.reset();
    area.render(buf.area, &buf);
    try testing.expectEqualStrings("x", buf.getCell(0, 0).bytes());
}
