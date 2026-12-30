//! `RegexTester`: a pattern, a text with the matches in it marked, and the
//! groups of the selected match. The application does the matching.

const TextInput = @import("text_input.zig").TextInput;
const text = @import("../text.zig");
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
pub const RegexMatch = struct {
    /// Bytes of the text, from and up to.
    start: usize,
    end: usize,
    groups: []const Group = &.{},

    pub const Group = struct {
        /// Its name or its number.
        name: []const u8,
        /// Null when it took no part in the match.
        range: ?[2]usize = null,
    };
};

pub const RegexTester = struct {
    pattern: *TextInput,
    /// Shown after the pattern, such as `gi`.
    flags: []const u8 = "",
    text: []const u8 = "",
    /// In order, and not overlapping.
    matches: []const RegexMatch = &.{},
    /// What is wrong with the pattern, and at which byte.
    problem: []const u8 = "",
    problem_at: ?usize = null,
    selected: usize = 0,
    focused: bool = true,
    changed: bool = false,
    style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    problem_style: Style = Style.default.withFg(.red),
    match_style: Style = Style.default.withFg(.green).withUnderline(),
    /// For every second match, since they can touch.
    other_match_style: Style = Style.default.withFg(.cyan).withUnderline(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether the pattern has to be run again, once.
    pub fn takeChanged(self: *RegexTester) bool {
        defer self.changed = false;
        return self.changed;
    }

    /// Up and Down go through the matches, and other keys edit the pattern.
    pub fn handleKey(self: *RegexTester, key: Key) !bool {
        if (!self.focused) return false;
        const n = self.matches.len;
        if (n > 0 and (key.is(.up) or key.is(.down))) {
            const at = @min(self.selected, n - 1);
            self.selected = if (key.is(.down)) (at + 1) % n else (at + n - 1) % n;
            return true;
        }
        const before = std.hash.Wyhash.hash(0, self.pattern.text());
        const consumed = try self.pattern.handleKey(key);
        if (std.hash.Wyhash.hash(0, self.pattern.text()) != before) self.changed = true;
        return consumed;
    }

    fn patternArea(self: RegexTester, area: Rect) Rect {
        const around = 2 +| text.width(self.flags);
        if (area.width <= around or area.height == 0) return .{};
        return .init(area.x + 1, area.y, area.width - around, 1);
    }

    pub fn handleMouse(self: *RegexTester, event: MouseEvent, area: Rect) bool {
        const input = self.patternArea(area);
        self.pattern.scrollToCursor(input.width);
        return self.pattern.handleMouse(event, input);
    }

    /// Where the terminal cursor belongs.
    pub fn cursorPosition(self: RegexTester, area: Rect) ?geometry.Position {
        if (!self.focused) return null;
        const input = self.patternArea(area);
        var shown = self.pattern.*;
        shown.scrollToCursor(input.width);
        return shown.cursorPosition(input);
    }

    pub fn render(self: RegexTester, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const input = self.patternArea(area);
        var shown = self.pattern.*;
        shown.focused = self.focused;
        shown.scrollToCursor(input.width);
        if (!input.isEmpty()) {
            _ = buf.setString(area.x, area.y, "/", 1, self.meta_style.over(self.style));
            shown.render(input, buf);
            _ = rows.left(.init(input.right(), area.y, area.right() - input.right(), 1), "/", self.meta_style.over(self.style), buf);
            _ = rows.left(.init(input.right() + 1, area.y, area.right() - input.right() - 1, 1), self.flags, self.meta_style.over(self.style), buf);
        }
        if (area.height < 2) return;
        self.renderStatus(shown.offset, input, rows.rowRect(area, 1), buf);
        if (area.height < 4) return;

        const groups = if (self.matches.len == 0 or self.problem.len > 0) &.{} else self.matches[@min(self.selected, self.matches.len - 1)].groups;
        const below = @min(groups.len, (area.height - 3) / 2);
        self.renderText(.init(area.x, area.y + 3, area.width, area.height - 3 - @as(u16, @intCast(below))), buf);
        for (groups[0..below], 0..) |group, i| {
            var rest = rows.rowRect(area, area.height - below + i);
            rest = rows.left(rest, group.name, self.meta_style.over(self.style), buf);
            rest = rows.left(rest, " = ", self.meta_style.over(self.style), buf);
            if (group.range) |range| rows.cut(rest, self.slice(range[0], range[1]), self.style, buf) else rows.cut(rest, "(none)", self.meta_style.over(self.style), buf);
        }
    }

    fn slice(self: RegexTester, start: usize, end: usize) []const u8 {
        const from = @min(start, self.text.len);
        return self.text[from..std.math.clamp(end, from, self.text.len)];
    }

    fn renderStatus(self: RegexTester, offset: u16, input: Rect, row: Rect, buf: *Buffer) void {
        var scratch: [64]u8 = undefined;
        if (self.problem.len > 0) {
            var rest = row;
            if (self.problem_at) |at| {
                const col = text.width(self.pattern.text()[0..@min(at, self.pattern.text().len)]) -| offset;
                const x = input.x -| row.x +| col;
                // The message goes after the caret, and before it near the edge.
                if (x < row.width) {
                    _ = buf.setString(row.x + x, row.y, "^", 1, self.problem_style.over(self.style));
                    if (row.width - x > text.width(self.problem) +| 2 or x < 8) {
                        const used = @min(x + 2, row.width);
                        rest = .init(row.x + used, row.y, row.width - used, 1);
                    } else rest.width = x -| 1;
                }
            }
            return rows.cut(rest, self.problem, self.problem_style.over(self.style), buf);
        }
        const n = self.matches.len;
        const label = if (self.pattern.text().len == 0)
            ""
        else if (n == 0)
            "no matches"
        else
            std.fmt.bufPrint(&scratch, "match {d} of {d}", .{ @min(self.selected, n - 1) + 1, n }) catch unreachable;
        rows.cut(row, label, self.meta_style.over(self.style), buf);
    }

    /// The line that the selected match starts in stays in sight.
    fn renderText(self: RegexTester, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const matches: []const RegexMatch = if (self.problem.len > 0) &.{} else self.matches;
        const at = if (matches.len == 0) 0 else @min(matches[@min(self.selected, matches.len - 1)].start, self.text.len);
        const line_of_match = std.mem.count(u8, self.text[0..at], "\n");
        const first = line_of_match -| (area.height - 1);

        var lines = std.mem.splitScalar(u8, self.text, '\n');
        for (0..first) |_| _ = lines.next();
        var m: usize = 0;
        for (0..area.height) |k| {
            const start = lines.index orelse return;
            const line = lines.next() orelse return;
            var x = area.x;
            var it = text.graphemes(std.mem.trimEnd(u8, line, "\r"));
            while (it.next()) |g| {
                const byte = start + g.offset;
                while (m < matches.len and matches[m].end <= byte) m += 1;
                const inside = m < matches.len and matches[m].start <= byte;
                const st = if (!inside) self.style else (if (m == @min(self.selected, matches.len - 1))
                    self.selected_style
                else if (m % 2 == 0) self.match_style else self.other_match_style).over(self.style);
                const w = if (g.cp == '\t') 1 else g.width;
                if (x + w > area.right()) break;
                x = buf.setString(x, area.y + @as(u16, @intCast(k)), if (g.cp == '\t') " " else g.bytes, w, st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "matches, groups and stepping" {
    var pattern: TextInput = .init(testing.allocator);
    defer pattern.deinit();
    try pattern.setText("(\\d)x");
    var tester: RegexTester = .{ .pattern = &pattern, .flags = "g", .text = "1x 2x\n3x", .matches = &.{
        .{ .start = 0, .end = 2, .groups = &.{.{ .name = "1", .range = .{ 0, 1 } }} },
        .{ .start = 3, .end = 5 },
        .{ .start = 6, .end = 8, .groups = &.{ .{ .name = "1", .range = .{ 6, 7 } }, .{ .name = "2" } } },
    } };
    try expectRender(testing.allocator, 18, 6, tester, "/(\\d)x          /g\nmatch 1 of 3\n\n1x 2x\n3x\n1 = 1");
    try testing.expect(try tester.handleKey(.{ .code = .up }));
    try expectRender(testing.allocator, 18, 7, tester, "/(\\d)x          /g\nmatch 3 of 3\n\n1x 2x\n3x\n1 = 3\n2 = (none)");
    try testing.expect(!tester.takeChanged());
    try testing.expect(try tester.handleKey(.{ .code = .{ .char = '+' } }));
    try testing.expect(tester.takeChanged());
}

test "a problem is shown at its place" {
    var pattern: TextInput = .init(testing.allocator);
    defer pattern.deinit();
    try pattern.setText("a(b");
    const tester: RegexTester = .{ .pattern = &pattern, .text = "ab", .problem = "not closed", .problem_at = 1 };
    try expectRender(testing.allocator, 20, 4, tester, "/a(b               /\n  ^ not closed\n\nab");
    for (0..20) |w| for (0..8) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        tester.render(buf.area, &buf);
    };
}
