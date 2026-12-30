//! `CodeEditor`: a `TextArea` for code. It closes brackets, indents, turns
//! lines into comments and marks the bracket that belongs to the one at the
//! cursor.

const TextArea = @import("text_area.zig").TextArea;
const edit = @import("../edit.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
pub const CodeEditor = struct {
    /// Holds the text. Set `language`, `line_numbers` and `markers` there.
    area: *TextArea,
    /// Starts a comment, for Ctrl+/. Empty turns that off.
    comment: []const u8 = "//",
    /// Indent with tabs instead of spaces.
    tabs: bool = false,
    auto_close: bool = true,
    focused: bool = true,
    line_style: Style = Style.default.withBold(),
    bracket_style: Style = Style.default.withReverse(),

    const pairs = [_][2]u8{ "()".*, "[]".*, "{}".*, "\"\"".* };
    /// Brackets further away than this are not looked for.
    const search_limit = 64 * 1024;

    fn unit(self: CodeEditor) []const u8 {
        return if (self.tabs) "\t" else (" " ** 16)[0..std.math.clamp(self.area.tab_width, 1, 16)];
    }

    fn next(self: CodeEditor) u8 {
        const items = self.area.value.items;
        return if (self.area.cursor < items.len) items[self.area.cursor] else '\n';
    }

    /// The keys of `TextArea`. Also, Tab and Shift+Tab indent the selected
    /// lines, Ctrl+/ turns them into comments, and Enter between two brackets
    /// opens a line for the block.
    pub fn handleKey(self: *CodeEditor, key: Key) !bool {
        if (!self.focused) return false;
        const area = self.area;
        area.focused = true;
        switch (key.code) {
            .tab => {
                if (key.mods.shift or edit.selection(area) != null) {
                    try self.changeLines(if (key.mods.shift) .outdent else .indent);
                } else if (self.tabs) {
                    try edit.insert(area, "\t");
                } else {
                    const step = self.unit();
                    try edit.insert(area, step[0 .. step.len - area.cursorRowCol().col % step.len]);
                }
                return true;
            },
            .enter => {
                if (!area.accepts_newlines) return false;
                try self.newLine();
                return true;
            },
            .backspace => if (edit.selection(area) == null and !key.mods.ctrl and !key.mods.alt and self.betweenPair()) {
                const at = area.cursor;
                try edit.replace(area, at - 1, at + 1, "");
                return true;
            },
            .char => |c| {
                // Many terminals send Ctrl+/ as Ctrl+_.
                if (key.mods.ctrl and (c == '/' or c == '_')) {
                    if (self.comment.len == 0) return false;
                    try self.changeLines(.comment);
                    return true;
                }
                if (self.auto_close and !key.mods.ctrl and !key.mods.alt and c < 0x80 and try self.typePair(@intCast(c))) return true;
            },
            else => {},
        }
        return area.handleKey(key);
    }

    fn betweenPair(self: CodeEditor) bool {
        const area = self.area;
        if (!self.auto_close or area.cursor == 0) return false;
        for (pairs) |pair| {
            if (area.value.items[area.cursor - 1] == pair[0] and self.next() == pair[1]) return true;
        }
        return false;
    }

    /// Returns whether it dealt with the character.
    fn typePair(self: *CodeEditor, c: u8) !bool {
        const area = self.area;
        const items = area.value.items;
        for (pairs) |pair| {
            const range = edit.selection(area);
            if (c == pair[1] and range == null and self.next() == c) {
                edit.moveTo(area, area.cursor + 1, false);
                return true;
            }
            if (c != pair[0]) continue;
            if (range) |r| {
                const inside = try std.mem.concat(area.allocator, u8, &.{ pair[0..1], items[r.start..r.end], pair[1..2] });
                defer area.allocator.free(inside);
                try edit.replace(area, r.start, r.end, inside);
                area.anchor = r.start + 1;
                area.cursor = r.end + 1;
                return true;
            }
            // Not in front of a word, and a quote not behind one either.
            if (std.mem.indexOfScalar(u8, " \t\r\n)]},;", self.next()) == null) return false;
            if (c == '"' and area.cursor > 0 and (std.ascii.isAlphanumeric(items[area.cursor - 1]) or items[area.cursor - 1] == '"' or items[area.cursor - 1] == '\\')) return false;
            try edit.insert(area, &pair);
            edit.moveTo(area, area.cursor - 1, false);
            return true;
        }
        return false;
    }

    fn newLine(self: *CodeEditor) !void {
        const area = self.area;
        const items = area.value.items;
        const from = if (edit.selection(area)) |range| range.start else area.cursor;
        const start = edit.lineBounds(items, from).start;
        var end = start;
        while (end < from and (items[end] == ' ' or items[end] == '\t')) end += 1;
        const opens = from > start and std.mem.indexOfScalar(u8, "([{", items[from - 1]) != null;
        const block = opens and edit.selection(area) == null and self.betweenPair();
        const indent = items[start..end];
        const inner: []const u8 = if (opens) self.unit() else "";
        const after: []const []const u8 = if (block) &.{ "\n", indent } else &.{ "", "" };
        const new = try std.mem.concat(area.allocator, u8, &.{ "\n", indent, inner, after[0], after[1] });
        defer area.allocator.free(new);
        const back = after[0].len + after[1].len;
        try edit.insert(area, new);
        if (back > 0) edit.moveTo(area, area.cursor - back, false);
    }

    const Change = enum { indent, outdent, comment };

    /// Changes the lines of the selection, as one step to undo.
    fn changeLines(self: *CodeEditor, wanted: Change) !void {
        const area = self.area;
        const items = area.value.items;
        const range = edit.selection(area) orelse edit.Range{ .start = area.cursor, .end = area.cursor };
        // A selection that ends at the start of a line is not about that line.
        const last = if (range.end > range.start and items[range.end - 1] == '\n') range.end - 1 else range.end;
        const start = edit.lineBounds(items, range.start).start;
        const end = edit.lineBounds(items, last).end;
        const whole = edit.selection(area) != null;

        // Comments go in one column, and are removed when all lines have one.
        var column: usize = std.math.maxInt(usize);
        var all_commented = true;
        var lines = std.mem.splitScalar(u8, items[start..end], '\n');
        while (lines.next()) |line| {
            const rest = std.mem.trimStart(u8, line, " \t");
            if (rest.len == 0) continue;
            column = @min(column, line.len - rest.len);
            if (!std.mem.startsWith(u8, rest, self.comment)) all_commented = false;
        }

        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(area.allocator);
        var cursor = area.cursor;
        var at = start;
        lines = std.mem.splitScalar(u8, items[start..end], '\n');
        while (lines.next()) |line| : (at += line.len + 1) {
            if (at > start) try out.append(area.allocator, '\n');
            const rest = std.mem.trimStart(u8, line, " \t");
            const blanks = line.len - rest.len;
            // What is taken out or put in, and where in the line.
            var where: usize = 0;
            var removed: usize = 0;
            var added: []const []const u8 = &.{};
            switch (wanted) {
                .indent => if (rest.len > 0 or !whole) {
                    added = &.{self.unit()};
                },
                .outdent => removed = if (line.len > 0 and line[0] == '\t') 1 else @min(blanks, self.unit().len),
                .comment => if (rest.len > 0) {
                    where = blanks;
                    if (all_commented) {
                        removed = self.comment.len;
                        if (removed < rest.len and rest[removed] == ' ') removed += 1;
                    } else {
                        where = column;
                        added = &.{ self.comment, " " };
                    }
                },
            }
            try out.appendSlice(area.allocator, line[0..where]);
            for (added) |part| {
                try out.appendSlice(area.allocator, part);
                if (area.cursor >= at + where) cursor += part.len;
            }
            try out.appendSlice(area.allocator, line[where + removed ..]);
            if (area.cursor > at + where) cursor -= @min(removed, area.cursor - at - where);
        }
        if (std.mem.eql(u8, out.items, items[start..end])) return;
        try edit.replace(area, start, end, out.items);
        area.cursor = if (whole) start + out.items.len else cursor;
        area.anchor = if (whole) start else null;
    }

    pub fn handleMouse(self: *CodeEditor, event: MouseEvent, area: Rect) bool {
        return self.area.handleMouse(event, area);
    }

    /// Scrolls so the cursor is visible. Call it after a key was handled.
    pub fn fit(self: *CodeEditor, area: Rect) void {
        self.area.fit(area);
    }

    pub fn cursorPosition(self: CodeEditor, area: Rect) ?geometry.Position {
        return if (self.focused) self.area.cursorPosition(area) else null;
    }

    /// The bracket that belongs to the one at the cursor or before it. Those
    /// in strings and comments count too.
    pub fn matchingBracket(self: CodeEditor) ?usize {
        const items = self.area.value.items;
        const cursor = @min(self.area.cursor, items.len);
        for ([_]?usize{ if (cursor < items.len) cursor else null, if (cursor > 0) cursor - 1 else null }) |candidate| {
            const at = candidate orelse continue;
            for (pairs[0..3]) |pair| {
                if (items[at] == pair[0]) {
                    var depth: usize = 0;
                    for (items[at..@min(items.len, at + search_limit)], at..) |byte, i| {
                        if (byte == pair[0]) depth += 1;
                        if (byte == pair[1]) depth -= 1;
                        if (depth == 0) return i;
                    }
                } else if (items[at] == pair[1]) {
                    var depth: usize = 0;
                    var i = at + 1;
                    while (i > at -| search_limit) {
                        i -= 1;
                        if (items[i] == pair[1]) depth += 1;
                        if (items[i] == pair[0]) depth -= 1;
                        if (depth == 0) return i;
                    }
                }
            }
        }
        return null;
    }

    pub fn render(self: CodeEditor, area: Rect, buf: *Buffer) void {
        var shown = self.area.*;
        shown.focused = self.focused;
        shown.render(area, buf);
        if (!self.focused) return;
        if (shown.cursorPosition(area)) |pos| buf.restyle(.init(area.x, pos.y, area.width, 1), self.line_style);
        shown.cursor = self.matchingBracket() orelse return;
        const inside = shown.body(area);
        // At the edge the position is only the nearest one.
        const pos = shown.cursorPosition(area) orelse return;
        const col = shown.cursorRowCol().col;
        if (!shown.wrap and col >= shown.scroll_x +| inside.width) return;
        buf.restyle(.init(pos.x, pos.y, 1, 1), self.bracket_style);
    }
};

const testing = std.testing;

fn typeAll(editor: *CodeEditor, keys: []const u8) !void {
    for (keys) |c| _ = try editor.handleKey(.{ .code = if (c == '\n') .enter else .{ .char = c } });
}

test "brackets close and Enter opens a block" {
    var area: TextArea = .init(testing.allocator);
    defer area.deinit();
    var editor: CodeEditor = .{ .area = &area };
    try typeAll(&editor, "f(a) {\nx");
    try testing.expectEqualStrings("f(a) {\n    x\n}", area.text());
    try area.setText("");
    try typeAll(&editor, "(");
    try testing.expectEqualStrings("()", area.text());
    _ = try editor.handleKey(.{ .code = .backspace });
    try testing.expectEqualStrings("", area.text());
    try area.setText("word");
    area.cursor = 0;
    try typeAll(&editor, "(");
    try testing.expectEqualStrings("(word", area.text());
    try area.setText("word");
    area.selectAll();
    try typeAll(&editor, "[");
    try testing.expectEqualStrings("[word]", area.text());
    try testing.expectEqualStrings("word", area.selected());
}

test "indenting and comments, with undo" {
    var area: TextArea = .init(testing.allocator);
    defer area.deinit();
    var editor: CodeEditor = .{ .area = &area };
    try area.setText("a\n\n  b");
    area.selectAll();
    _ = try editor.handleKey(.{ .code = .tab });
    try testing.expectEqualStrings("    a\n\n      b", area.text());
    _ = try editor.handleKey(.{ .code = .tab, .mods = .{ .shift = true } });
    try testing.expectEqualStrings("a\n\n  b", area.text());
    const slash: Key = .{ .code = .{ .char = '/' }, .mods = .{ .ctrl = true } };
    _ = try editor.handleKey(slash);
    try testing.expectEqualStrings("// a\n\n//   b", area.text());
    _ = try editor.handleKey(slash);
    try testing.expectEqualStrings("a\n\n  b", area.text());
    _ = try editor.handleKey(.{ .code = .{ .char = 'z' }, .mods = .{ .ctrl = true } });
    try testing.expectEqualStrings("// a\n\n//   b", area.text());

    try area.setText("  cook();");
    area.cursor = 4;
    _ = try editor.handleKey(slash);
    try testing.expectEqualStrings("  // cook();", area.text());
    try testing.expectEqual(7, area.cursor);
    _ = try editor.handleKey(slash);
    try testing.expectEqual(4, area.cursor);
    _ = try editor.handleKey(.{ .code = .tab, .mods = .{ .shift = true } });
    try testing.expectEqualStrings("cook();", area.text());
    try testing.expectEqual(2, area.cursor);
}

test "the other bracket is marked" {
    var area: TextArea = .init(testing.allocator);
    defer area.deinit();
    const editor: CodeEditor = .{ .area = &area };
    try area.setText("a(b[c])");
    try testing.expectEqual(1, editor.matchingBracket());
    area.cursor = 1;
    try testing.expectEqual(6, editor.matchingBracket());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 10, 1));
    defer buf.deinit();
    editor.render(buf.area, &buf);
    try testing.expect(buf.getCell(6, 0).style.mods.reverse);
    try testing.expect(!buf.getCell(5, 0).style.mods.reverse);
    try area.setText("((");
    try testing.expectEqual(null, editor.matchingBracket());
    for (0..5) |w| for (0..3) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        editor.render(small.area, &small);
    };
}
