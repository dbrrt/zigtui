//! `TextArea`: a multi-line editable field.
//!
//! Like `TextInput` it owns its text, reports which keys it consumed, and
//! has the same selection, clipboard and undo. It also moves across lines,
//! scrolls, and can wrap long lines and number them.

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

pub const TextArea = struct {
    value: std.ArrayList(u8) = .empty,
    allocator: std.mem.Allocator,
    /// Cursor as a byte offset into `value`, always on a codepoint
    /// boundary.
    cursor: usize = 0,
    /// First visible row.
    scroll: u16 = 0,
    /// First visible column. Stays 0 with `wrap`.
    scroll_x: u16 = 0,
    placeholder: []const u8 = "",
    style: Style = .{},
    placeholder_style: Style = Style.default.withDim(),
    focused: bool = true,
    /// Enter inserts a newline when true; when false it is left for the
    /// caller, which is what you want for a submit-on-enter form.
    accepts_newlines: bool = true,
    /// Continue long lines on the next row. Needs `fit` before `render`.
    wrap: bool = false,
    /// Number the lines at the left.
    line_numbers: bool = false,
    /// Signs at the left of some lines, such as errors or breakpoints.
    markers: []const Marker = &.{},
    gutter_style: Style = Style.default.withDim(),
    /// Start a new line with the blanks of the one before.
    auto_indent: bool = false,
    /// Columns between tab stops.
    tab_width: u16 = 4,
    /// What Tab inserts. By default it is left for moving the focus.
    tab_key: enum { none, spaces, tab } = .none,
    /// Other end of the selection, or null for none.
    anchor: ?usize = null,
    selection_style: Style = Style.default.withReverse(),
    history: edit.History = .{},
    clipboard: std.ArrayList(u8) = .empty,
    copied: bool = false,
    dragging: bool = false,
    /// Size of the text on screen, set by `fit`.
    columns: u16 = 0,
    page: u16 = 10,

    pub const Marker = struct {
        /// Counted from zero.
        line: usize,
        symbol: []const u8 = "●",
        style: Style = .{},
    };

    pub fn init(allocator: std.mem.Allocator) TextArea {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *TextArea) void {
        self.value.deinit(self.allocator);
        self.clipboard.deinit(self.allocator);
        self.history.deinit(self.allocator);
        self.* = undefined;
    }

    pub fn text(self: *const TextArea) []const u8 {
        return self.value.items;
    }

    /// Replaces the text. This cannot be undone.
    pub fn setText(self: *TextArea, new_text: []const u8) !void {
        try self.value.ensureTotalCapacity(self.allocator, new_text.len);
        self.clear();
        self.value.appendSliceAssumeCapacity(new_text);
        self.cursor = self.value.items.len;
    }

    pub fn clear(self: *TextArea) void {
        self.value.clearRetainingCapacity();
        self.history.clear(self.allocator);
        self.cursor = 0;
        self.anchor = null;
        self.scroll = 0;
        self.scroll_x = 0;
    }

    /// The selected text, empty when nothing is selected.
    pub fn selected(self: *const TextArea) []const u8 {
        const range = edit.selection(self) orelse return "";
        return self.value.items[range.start..range.end];
    }

    pub fn selectAll(self: *TextArea) void {
        self.anchor = 0;
        self.cursor = self.value.items.len;
    }

    /// Text that was just copied or cut, once. Valid until the next key.
    pub fn takeCopied(self: *TextArea) ?[]const u8 {
        defer self.copied = false;
        return if (self.copied) self.clipboard.items else null;
    }

    /// Inserts text from a `.paste` event.
    pub fn paste(self: *TextArea, pasted: []const u8) !void {
        self.history.sealed = true;
        if (pasted.len > 0) try edit.insert(self, pasted);
        self.history.sealed = true;
    }

    /// Number of lines in the value; always at least one.
    pub fn lineCount(self: *const TextArea) u16 {
        return std.math.lossyCast(u16, std.mem.count(u8, self.value.items, "\n") + 1);
    }

    /// Cursor position as a (line, column) pair, both zero-based. The
    /// column is measured in display columns, not bytes.
    pub fn cursorRowCol(self: *const TextArea) struct { row: u16, col: u16 } {
        const items = self.value.items;
        const bounds = edit.lineBounds(items, self.cursor);
        return .{
            .row = std.math.lossyCast(u16, std.mem.count(u8, items[0..self.cursor], "\n")),
            .col = self.columnsOf(items[bounds.start..self.cursor]),
        };
    }

    fn widthAt(self: *const TextArea, col: u16, g: txt.Grapheme) u16 {
        if (g.cp != '\t') return g.width;
        const stop = @max(self.tab_width, 1);
        return stop - col % stop;
    }

    fn columnsOf(self: *const TextArea, part: []const u8) u16 {
        var col: u16 = 0;
        var it = txt.graphemes(part);
        while (it.next()) |g| col +|= self.widthAt(col, g);
        return col;
    }

    /// One row on screen: a line, or a piece of one when wrapping.
    const Row = struct {
        line: usize,
        start: usize,
        end: usize,
        /// The line starts or ends in this row.
        first: bool,
        last: bool,
    };

    const Rows = struct {
        area: *const TextArea,
        line: usize = 0,
        start: usize = 0,
        first: bool = true,
        done: bool = false,

        fn next(self: *Rows) ?Row {
            if (self.done) return null;
            const items = self.area.value.items;
            const line_end = std.mem.indexOfScalarPos(u8, items, self.start, '\n') orelse items.len;
            const end = if (self.area.wrap and self.area.columns > 0) self.breakAt(line_end) else line_end;
            const row: Row = .{ .line = self.line, .start = self.start, .end = end, .first = self.first, .last = end == line_end };
            self.first = row.last;
            self.start = end;
            if (row.last) {
                self.line += 1;
                self.start = end + 1;
                self.done = end == items.len;
            }
            return row;
        }

        /// Where the row starting at `start` ends. Blanks may hang over the
        /// edge, so that the next row starts with a word.
        fn breakAt(self: *Rows, line_end: usize) usize {
            var col: u16 = 0;
            var possible: ?usize = null;
            var after_wide = false;
            var it = txt.graphemes(self.area.value.items[self.start..line_end]);
            while (it.next()) |g| {
                const at = self.start + g.offset;
                const blank = g.cp == ' ' or g.cp == '\t';
                if (g.offset > 0 and (g.width == 2 or after_wide) and !blank) possible = at;
                const w = self.area.widthAt(col, g);
                if (col +| w > self.area.columns and !blank and g.offset > 0) return possible orelse at;
                col +|= w;
                if (blank) possible = at + g.bytes.len;
                after_wide = g.width == 2;
            }
            return line_end;
        }
    };

    /// The row the cursor is on, its number and the cursor's column in it.
    fn cursorRow(self: *const TextArea) struct { row: Row, index: u16, col: u16 } {
        var rows: Rows = .{ .area = self };
        var index: u16 = 0;
        while (rows.next()) |row| : (index +|= 1) {
            // Between two rows of a line it belongs to the second.
            if (self.cursor < row.end or (self.cursor == row.end and row.last))
                return .{ .row = row, .index = index, .col = self.columnsOf(self.value.items[row.start..self.cursor]) };
        }
        unreachable;
    }

    /// The position in `row` nearest to a column.
    fn indexInRow(self: *const TextArea, row: Row, target: u16) usize {
        var col: u16 = 0;
        var last = row.start;
        var it = txt.graphemes(self.value.items[row.start..row.end]);
        while (it.next()) |g| {
            col +|= self.widthAt(col, g);
            last = row.start + g.offset;
            if (col > target) return last;
        }
        // The very end of a wrapped row is the start of the next.
        return if (row.last) row.end else last;
    }

    fn gutterWidth(self: *const TextArea) u16 {
        var w: u16 = if (self.markers.len > 0) 2 else 0;
        if (self.line_numbers) w += self.numberWidth() + 1;
        return w;
    }

    fn numberWidth(self: *const TextArea) u16 {
        return @intCast(std.fmt.count("{d}", .{std.mem.count(u8, self.value.items, "\n") + 1}));
    }

    /// The part of `area` the text goes in, right of the gutter.
    fn body(self: *const TextArea, area: Rect) Rect {
        const gutter = @min(self.gutterWidth(), area.width);
        return .init(area.x + gutter, area.y, area.width - gutter, area.height);
    }

    /// Handles one key, returning whether it was consumed.
    pub fn handleKey(self: *TextArea, key: Key) !bool {
        if (!self.focused) return false;
        self.copied = false;

        switch (key.code) {
            .char => |cp| {
                if (key.mods.ctrl or key.mods.alt) return self.handleShared(key);
                var encoded: [4]u8 = undefined;
                const n = std.unicode.utf8Encode(cp, &encoded) catch return false;
                try edit.insert(self, encoded[0..n]);
                return true;
            },
            .enter => {
                if (!self.accepts_newlines) return false;
                try self.insertNewline();
                return true;
            },
            .tab => {
                if (self.tab_key == .none or key.mods.shift) return false;
                if (self.tab_key == .tab) {
                    try edit.insert(self, "\t");
                } else {
                    const col = self.cursorRowCol().col;
                    const stop = std.math.clamp(self.tab_width, 1, 16);
                    try edit.insert(self, (" " ** 16)[0 .. stop - col % stop]);
                }
                return true;
            },
            .up => self.moveRows(-1, key.mods.shift),
            .down => self.moveRows(1, key.mods.shift),
            .page_up => self.moveRows(-@as(i32, self.page), key.mods.shift),
            .page_down => self.moveRows(self.page, key.mods.shift),
            else => return self.handleShared(key),
        }
        return true;
    }

    fn handleShared(self: *TextArea, key: Key) !bool {
        if (key.matches('v', .{ .ctrl = true })) {
            if (self.clipboard.items.len == 0) return false;
            try self.paste(self.clipboard.items);
            return true;
        }
        const consumed = try edit.handleKey(self, key, false);
        self.copied = consumed and key.mods.ctrl and key.code == .char and
            (key.code.char == 'c' or key.code.char == 'x');
        return consumed;
    }

    fn insertNewline(self: *TextArea) !void {
        const items = self.value.items;
        const from = if (edit.selection(self)) |range| range.start else self.cursor;
        const start = edit.lineBounds(items, from).start;
        var end = start;
        if (self.auto_indent) {
            while (end < from and (items[end] == ' ' or items[end] == '\t')) end += 1;
        }
        const line = try std.mem.concat(self.allocator, u8, &.{ "\n", items[start..end] });
        defer self.allocator.free(line);
        try edit.insert(self, line);
    }

    /// Moves the cursor some rows, keeping the column where possible and
    /// clamping to the target row's length.
    fn moveRows(self: *TextArea, by: i32, extend: bool) void {
        const here = self.cursorRow();
        const target = @max(0, @as(i32, here.index) + by);
        var rows: Rows = .{ .area = self };
        var row = rows.next().?;
        var i: i32 = 0;
        while (i < target) : (i += 1) row = rows.next() orelse break;
        // Already on the first or last row.
        if (i == here.index) return if (extend) edit.moveTo(self, self.cursor, true);
        edit.moveTo(self, self.indexInRow(row, here.col), extend);
    }

    /// A left press moves the cursor, a drag selects, and the wheel scrolls.
    /// Returns whether the event was consumed. `area` is the one passed to
    /// `render`.
    ///
    /// The wheel moves `scroll` and leaves the cursor alone, so call `fit`
    /// when a key was handled, not every frame.
    pub fn handleMouse(self: *TextArea, event: MouseEvent, area: Rect) bool {
        const inside = self.body(area);
        if (!self.dragging) {
            if (!area.contains(event.position())) return false;
            if (event.scrolled(self.scroll, self.rowCount() -| area.height)) |scroll| {
                self.scroll = std.math.lossyCast(u16, scroll);
                return true;
            }
            if (!event.isLeft(.press)) return false;
            self.dragging = true;
        } else if (!event.isLeft(.drag)) {
            self.dragging = false;
            return event.isLeft(.release);
        }
        const wanted = if (event.row < area.y) self.scroll -| 1 else self.scroll +| (event.row - area.y);
        var rows: Rows = .{ .area = self };
        var row = rows.next().?;
        for (0..wanted) |_| row = rows.next() orelse break;
        const extend = event.action == .drag or event.mods.shift;
        edit.moveTo(self, self.indexInRow(row, self.scroll_x +| self.orderedColumn(row, inside.width, event.col -| inside.x, .stored)), extend);
        return true;
    }

    fn rowCount(self: *const TextArea) usize {
        var n: usize = 0;
        var rows: Rows = .{ .area = self };
        while (rows.next()) |_| n += 1;
        return n;
    }

    /// Scrolls so the cursor line is visible in a field `height` rows tall.
    /// `fit` also scrolls sideways, and is needed for `wrap`.
    pub fn scrollToCursor(self: *TextArea, height: u16) void {
        if (height == 0) return;
        self.page = height;
        const row = self.cursorRow().index;
        if (row < self.scroll) {
            self.scroll = row;
        } else if (row >= self.scroll +| height) {
            self.scroll = row - height + 1;
        }
    }

    /// Takes on the size of `area` and scrolls so the cursor is visible.
    pub fn fit(self: *TextArea, area: Rect) void {
        const inside = self.body(area);
        // The cursor needs a column after the last letter.
        self.columns = @max(inside.width, 2) - 1;
        self.scrollToCursor(inside.height);
        if (self.wrap) {
            self.scroll_x = 0;
        } else if (inside.width > 0) {
            const col = self.cursorRow().col;
            if (col < self.scroll_x) self.scroll_x = col;
            if (col >= self.scroll_x +| inside.width) self.scroll_x = col - inside.width + 1;
        }
    }

    /// Where the terminal cursor belongs. Returns null when unfocused or
    /// when the cursor has scrolled out of view.
    pub fn cursorPosition(self: *const TextArea, area: Rect) ?Position {
        const inside = self.body(area);
        if (!self.focused or inside.isEmpty()) return null;
        const at = self.cursorRow();
        if (at.index < self.scroll or at.col < self.scroll_x) return null;
        const y = at.index - self.scroll;
        if (y >= area.height) return null;
        return .{ .x = inside.x + @min(self.orderedColumn(at.row, inside.width, at.col - self.scroll_x, .shown), inside.width - 1), .y = area.y + y };
    }

    pub fn render(self: TextArea, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const inside = self.body(area);

        if (self.value.items.len == 0 and self.placeholder.len > 0)
            _ = buf.setString(inside.x, inside.y, self.placeholder, inside.width, self.placeholder_style);

        var rows: Rows = .{ .area = &self };
        for (0..self.scroll) |_| _ = rows.next() orelse return;
        var y = area.y;
        while (y < area.bottom()) : (y += 1) {
            const row = rows.next() orelse return;
            if (row.first and inside.x > area.x) self.renderGutter(row.line, .init(area.x, y, inside.x - area.x, 1), buf);
            self.renderRow(row, .init(inside.x, y, inside.width, 1), buf);
        }
    }

    fn renderGutter(self: *const TextArea, line: usize, area: Rect, buf: *Buffer) void {
        var x = area.x;
        if (self.markers.len > 0) {
            for (self.markers) |marker| {
                if (marker.line == line) _ = buf.setString(x, area.y, marker.symbol, @min(2, area.width), marker.style);
            }
            x += 2;
        }
        if (!self.line_numbers or x >= area.right()) return;
        var scratch: [24]u8 = undefined;
        const number = std.fmt.bufPrint(&scratch, "{d}", .{line + 1}) catch unreachable;
        x += self.numberWidth() - @as(u16, @intCast(number.len));
        _ = buf.setString(x, area.y, number, area.right() -| x, self.gutter_style);
    }

    /// See `TextInput.orderedColumn`.
    fn orderedColumn(self: *const TextArea, row: Row, width: u16, col: u16, to: edit.Order) u16 {
        if (!bidi.hasRtl(self.value.items[row.start..row.end])) return col;
        var storage: edit.RowStorage = undefined;
        var buf = edit.rowBuffer(&storage, width) orelse return col;
        self.renderStored(row, buf.area, &buf);
        return edit.orderedColumn(&buf, bidi.paragraphDirection(self.value.items, row.start), col, to);
    }

    fn renderRow(self: *const TextArea, row: Row, area: Rect, buf: *Buffer) void {
        self.renderStored(row, area, buf);
        // Only rows with such text, so that the others of the paragraph stay
        // where the cursor is worked out to be.
        if (bidi.hasRtl(self.value.items[row.start..row.end]))
            buf.orderLine(area.x, area.y, area.width, bidi.paragraphDirection(self.value.items, row.start));
    }

    fn renderStored(self: *const TextArea, row: Row, area: Rect, buf: *Buffer) void {
        const range = if (self.focused) edit.selection(self) else null;
        const highlighted = self.selection_style.over(self.style);
        var col: u16 = 0;
        var it = txt.graphemes(self.value.items[row.start..row.end]);
        while (it.next()) |g| {
            const at = row.start + g.offset;
            const w = self.widthAt(col, g);
            defer col +|= w;
            if (col < self.scroll_x) continue;
            const x = col - self.scroll_x;
            if (x +| w > area.width) {
                // A blank may hang over the edge.
                if (g.width == 2) return;
                if (x >= area.width) return;
            }
            const st = if (range != null and at >= range.?.start and at < range.?.end) highlighted else self.style;
            if (g.cp == '\t') {
                buf.fill(.init(area.x + x, area.y, @min(w, area.width - x), 1), " ", st);
            } else _ = buf.setCell(area.x + x, area.y, g.bytes, st);
        }
        // Show that the line break is selected too.
        const r = range orelse return;
        if (row.last and row.end >= r.start and row.end < r.end and col >= self.scroll_x and col - self.scroll_x < area.width)
            _ = buf.setCell(area.x + col - self.scroll_x, area.y, " ", highlighted);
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

const expectRender = @import("../testing.zig").expectRender;

test "wrapped lines keep words whole and the cursor on its row" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    area.wrap = true;
    area.line_numbers = true;
    try area.setText("the soup is hot\n\nok");
    const at: Rect = .init(0, 0, 11, 6);
    area.fit(at);
    try expectRender(testing.allocator, 11, 6, area,
        \\1 the soup
        \\  is hot
        \\2
        \\3 ok
    );
    area.cursor = 9; // before "is"
    try testing.expectEqual(Position{ .x = 2, .y = 1 }, area.cursorPosition(at).?);
    _ = try area.handleKey(.{ .code = .up });
    try testing.expectEqual(0, area.cursor);
    _ = try area.handleKey(.{ .code = .down });
    _ = try area.handleKey(.{ .code = .down });
    try testing.expectEqual(16, area.cursor);
}

test "long words, wide characters and narrow fields all wrap" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    area.wrap = true;
    try area.setText("abcdefg 世界世界 x");
    for (0..12) |width| {
        const at: Rect = .init(0, 0, @intCast(width), 3);
        area.fit(at);
        for (0..area.text().len + 1) |i| {
            if (i < area.text().len and area.text()[i] & 0xc0 == 0x80) continue;
            area.cursor = i;
            _ = area.cursorPosition(at);
        }
        var buf = try Buffer.init(testing.allocator, at);
        defer buf.deinit();
        area.render(at, &buf);
    }
    area.scroll = 0;
    area.fit(.init(0, 0, 6, 9));
    try expectRender(testing.allocator, 6, 9, area, "abcde\nfg 世\n界世\n界 x");
}

test "tabs reach their stops and lines keep their indent" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    area.auto_indent = true;
    try testing.expect(!try area.handleKey(.{ .code = .tab }));
    area.tab_key = .spaces;
    _ = try area.handleKey(charKey('a'));
    _ = try area.handleKey(.{ .code = .tab });
    try testing.expectEqualStrings("a   ", area.text());
    try area.setText("  if\ta");
    _ = try area.handleKey(.{ .code = .enter });
    try testing.expectEqualStrings("  if\ta\n  ", area.text());
    try testing.expectEqual(2, area.cursorRowCol().col);
    try area.setText("a\tb");
    try expectRender(testing.allocator, 8, 1, area, "a   b");
    try testing.expectEqual(5, area.cursorRowCol().col);
}

test "a selection across lines can be cut and undone" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    try area.setText("ab\ncd\nef");
    area.cursor = 1;
    _ = try area.handleKey(.{ .code = .down, .mods = .{ .shift = true } });
    try testing.expectEqualStrings("b\nc", area.selected());

    var buf = try Buffer.init(testing.allocator, .init(0, 0, 4, 3));
    defer buf.deinit();
    area.render(buf.area, &buf);
    try testing.expect(!buf.getCell(0, 0).style.mods.reverse);
    try testing.expect(buf.getCell(1, 0).style.mods.reverse);
    try testing.expect(buf.getCell(2, 0).style.mods.reverse); // the line break
    try testing.expect(buf.getCell(0, 1).style.mods.reverse);
    try testing.expect(!buf.getCell(1, 1).style.mods.reverse);

    _ = try area.handleKey(.{ .code = .{ .char = 'x' }, .mods = .{ .ctrl = true } });
    try testing.expectEqualStrings("ad\nef", area.text());
    try testing.expectEqualStrings("b\nc", area.takeCopied().?);
    _ = try area.handleKey(.{ .code = .{ .char = 'z' }, .mods = .{ .ctrl = true } });
    try testing.expectEqualStrings("ab\ncd\nef", area.text());
}

test "markers, sideways scrolling and the mouse" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    area.markers = &.{.{ .line = 1, .symbol = "!" }};
    try area.setText("0123456789\nabc");
    area.cursor = 9;
    const at: Rect = .init(0, 0, 7, 2);
    area.fit(at);
    try expectRender(testing.allocator, 7, 2, area, "  56789\n!");
    try testing.expectEqual(Position{ .x = 6, .y = 0 }, area.cursorPosition(at).?);

    try testing.expect(area.handleMouse(.{ .col = 3, .row = 0, .button = .left, .action = .press }, at));
    try testing.expectEqual(6, area.cursor);
    try testing.expect(area.handleMouse(.{ .col = 0, .row = 9, .button = .left, .action = .drag }, at));
    try testing.expectEqual(14, area.cursor);
    try testing.expect(area.handleMouse(.{ .col = 0, .row = 9, .button = .left, .action = .release }, at));
}

test "right-to-left lines in a text area" {
    var area = TextArea.init(testing.allocator);
    defer area.deinit();
    try area.setText("ab\n\u{5d0}\u{5d1}\ncd");
    const at: Rect = .init(0, 0, 6, 3);
    try expectRender(testing.allocator, 6, 3, area, "ab\n    \u{5d1}\u{5d0}\ncd");
    // From "c" to the left ends up behind the letter on the left, the end.
    area.cursor = 8;
    _ = try area.handleKey(.{ .code = .left });
    try testing.expectEqual(7, area.cursor);
    try testing.expectEqual(3, area.cursorPosition(at).?.x);
    _ = try area.handleKey(.{ .code = .left });
    try testing.expectEqual(8, area.cursor);
    _ = area.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, at);
    try testing.expectEqual(3, area.cursor);
}
