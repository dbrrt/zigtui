//! `FindReplaceBar`: the search field of an editor, with its switches, the
//! number of matches, and a second row for replacing.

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
pub const FindOptions = struct {
    match_case: bool = false,
    whole_word: bool = false,
    /// Left to the application: the library has no regular expressions.
    regex: bool = false,
};

/// The next match in `content` that starts at `from` or later, by its bytes
/// from and up to. For plain text only, and ignoring case for ASCII only.
pub fn findNext(content: []const u8, query: []const u8, from: usize, options: FindOptions) ?[2]usize {
    if (query.len == 0) return null;
    var at = from;
    while (at <= content.len) {
        const start = (if (options.match_case) std.mem.indexOfPos(u8, content, at, query) else std.ascii.indexOfIgnoreCasePos(content, at, query)) orelse return null;
        const end = start + query.len;
        if (!options.whole_word or (!(start > 0 and isWord(content[start - 1])) and !(end < content.len and isWord(content[end])))) return .{ start, end };
        at = start + 1;
    }
    return null;
}

fn isWord(byte: u8) bool {
    return std.ascii.isAlphanumeric(byte) or byte == '_' or byte >= 0x80;
}

pub const FindReplaceBar = struct {
    query: *TextInput,
    /// Shows the second row.
    replacement: ?*TextInput = null,
    options: FindOptions = .{},
    /// The match that is selected, counted from zero, and how many there are.
    match: ?usize = null,
    matches: usize = 0,
    in_replacement: bool = false,
    focused: bool = true,
    action: ?Action = null,
    style: Style = .{},
    label_style: Style = Style.default.withDim(),
    input_style: Style = Style.default.withUnderline(),
    on_style: Style = Style.default.withReverse(),
    none_style: Style = Style.default.withFg(.red),

    pub const Action = enum { search, next, previous, replace, replace_all, close };

    /// What to do after a key or a click, once.
    pub fn takeAction(self: *FindReplaceBar) ?Action {
        defer self.action = null;
        return self.action;
    }

    const switches = [_]struct { sign: []const u8, field: []const u8 }{
        .{ .sign = "Aa", .field = "match_case" },
        .{ .sign = "W", .field = "whole_word" },
        .{ .sign = ".*", .field = "regex" },
    };
    const buttons = [_]struct { label: []const u8, action: Action }{
        .{ .label = "Replace", .action = .replace },
        .{ .label = "All", .action = .replace_all },
    };
    const label_width = 8;
    /// Enough for the switches and the count.
    const side_width = 24;

    fn inputArea(area: Rect, row: u16) Rect {
        if (row >= area.height) return .{};
        const before: u16 = if (area.width >= label_width + side_width + 6) label_width else 0;
        const after: u16 = if (area.width >= side_width + 6) side_width else 0;
        return .init(area.x + before, area.y + row, area.width - before - after, 1);
    }

    /// Where a switch or a button is, or null when there is no room.
    fn partArea(area: Rect, row: u16, index: usize) ?Rect {
        const input = inputArea(area, row);
        if (input.isEmpty() or input.right() == area.right()) return null;
        var x = input.right() + 1;
        for (0..index) |i| x += text.width(if (row == 0) switches[i].sign else buttons[i].label) + if (row == 0) @as(u16, 1) else 3;
        const w = if (row == 0) text.width(switches[index].sign) else text.width(buttons[index].label) + 2;
        return .init(x, area.y + row, w, 1);
    }

    fn toggle(self: *FindReplaceBar, index: usize) void {
        inline for (switches, 0..) |s, i| {
            if (i == index) @field(self.options, s.field) = !@field(self.options, s.field);
        }
        self.action = .search;
    }

    /// Enter goes to the next match and Shift+Enter to the one before. In the
    /// second field Enter replaces, and with Alt it replaces all. Tab changes
    /// between the fields, Alt+C, Alt+W and Alt+R are the switches, and
    /// Escape closes.
    pub fn handleKey(self: *FindReplaceBar, key: Key) !bool {
        if (!self.focused) return false;
        const replacing = self.in_replacement and self.replacement != null;
        switch (key.code) {
            .escape => self.action = .close,
            .enter => self.action = if (replacing)
                (if (key.mods.alt) .replace_all else .replace)
            else if (key.mods.shift) .previous else .next,
            .down => self.action = .next,
            .up => self.action = .previous,
            .tab => {
                if (self.replacement == null) return false;
                self.in_replacement = !replacing;
            },
            else => {
                for ("cwr", 0..) |c, i| if (key.matches(c, .{ .alt = true })) {
                    self.toggle(i);
                    return true;
                };
                if (replacing) return self.replacement.?.handleKey(key);
                const before = std.hash.Wyhash.hash(0, self.query.text());
                const consumed = try self.query.handleKey(key);
                if (std.hash.Wyhash.hash(0, self.query.text()) != before) self.action = .search;
                return consumed;
            },
        }
        return true;
    }

    /// Clicks on the fields, the switches and the buttons.
    pub fn handleMouse(self: *FindReplaceBar, event: MouseEvent, area: Rect) bool {
        const pos = event.position();
        if (!area.contains(pos)) return false;
        if (event.isLeft(.press)) {
            for (0..switches.len) |i| if (partArea(area, 0, i)) |part| if (part.contains(pos)) {
                self.toggle(i);
                return true;
            };
            if (self.replacement != null) for (buttons, 0..) |button, i| if (partArea(area, 1, i)) |part| if (part.contains(pos)) {
                self.action = button.action;
                return true;
            };
        }
        // As it is drawn, see `renderInput`.
        self.query.scrollToCursor(inputArea(area, 0).width);
        if (self.query.handleMouse(event, inputArea(area, 0))) {
            self.in_replacement = false;
            return true;
        }
        const replacement = self.replacement orelse return false;
        replacement.scrollToCursor(inputArea(area, 1).width);
        if (!replacement.handleMouse(event, inputArea(area, 1))) return false;
        self.in_replacement = true;
        return true;
    }

    /// Where the terminal cursor belongs.
    pub fn cursorPosition(self: FindReplaceBar, area: Rect) ?geometry.Position {
        if (!self.focused) return null;
        const replacing = self.in_replacement and self.replacement != null;
        var shown = if (replacing) self.replacement.?.* else self.query.*;
        const input = inputArea(area, @intFromBool(replacing));
        shown.scrollToCursor(input.width);
        return shown.cursorPosition(input);
    }

    pub fn render(self: FindReplaceBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const replacing = self.in_replacement and self.replacement != null;
        self.renderInput(self.query, "Find", self.focused and !replacing, area, 0, buf);
        inline for (switches, 0..) |s, i| {
            if (partArea(area, 0, i)) |part| {
                const st = if (@field(self.options, s.field)) self.on_style else self.label_style;
                _ = buf.setString(part.x, part.y, s.sign, part.width, st.over(self.style));
            }
        }
        if (partArea(area, 0, switches.len - 1)) |last| {
            var scratch: [64]u8 = undefined;
            const none = self.matches == 0 and self.query.text().len > 0;
            const count = if (self.query.text().len == 0)
                ""
            else if (none)
                "no matches"
            else if (self.match) |match|
                std.fmt.bufPrint(&scratch, "{d}/{d}", .{ @min(match, self.matches - 1) + 1, self.matches }) catch unreachable
            else
                std.fmt.bufPrint(&scratch, "{d} found", .{self.matches}) catch unreachable;
            rows.cut(.init(last.right() + 2, area.y, area.right() - last.right() - 2, 1), count, (if (none) self.none_style else self.label_style).over(self.style), buf);
        }

        const replacement = self.replacement orelse return;
        if (area.height < 2) return;
        self.renderInput(replacement, "Replace", self.focused and replacing, area, 1, buf);
        for (buttons, 0..) |button, i| {
            const part = partArea(area, 1, i) orelse return;
            var rest = rows.left(part, "[", self.label_style.over(self.style), buf);
            rest = rows.left(rest, button.label, self.style, buf);
            _ = rows.left(rest, "]", self.label_style.over(self.style), buf);
        }
    }

    fn renderInput(self: FindReplaceBar, input: *const TextInput, label: []const u8, focused: bool, area: Rect, row: u16, buf: *Buffer) void {
        const at = inputArea(area, row);
        if (at.x > area.x) _ = buf.setString(area.x, at.y, label, label_width - 1, self.label_style.over(self.style));
        var shown = input.*;
        shown.focused = focused;
        shown.scrollToCursor(at.width);
        shown.render(at, buf);
        buf.restyle(at, self.input_style);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "finding plain text" {
    try testing.expectEqual([2]usize{ 4, 8 }, findNext("tea Soup soup", "soup", 0, .{}).?);
    try testing.expectEqual([2]usize{ 9, 13 }, findNext("tea Soup soup", "soup", 0, .{ .match_case = true }).?);
    try testing.expectEqual([2]usize{ 6, 9 }, findNext("steam tea", "tea", 0, .{ .whole_word = true }).?);
    try testing.expectEqual(null, findNext("tea", "tea", 1, .{}));
    try testing.expectEqual(null, findNext("tea", "", 0, .{}));
    try testing.expectEqual(null, findNext("", "a", 5, .{}));
}

test "keys search, step and replace" {
    var query: TextInput = .init(testing.allocator);
    defer query.deinit();
    var other: TextInput = .init(testing.allocator);
    defer other.deinit();
    var bar: FindReplaceBar = .{ .query = &query, .replacement = &other };
    try testing.expect(try bar.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expectEqual(.search, bar.takeAction().?);
    try testing.expect(try bar.handleKey(.{ .code = .left }));
    try testing.expectEqual(null, bar.takeAction());
    try testing.expect(try bar.handleKey(.{ .code = .enter }));
    try testing.expectEqual(.next, bar.takeAction().?);
    try testing.expect(try bar.handleKey(.{ .code = .{ .char = 'c' }, .mods = .{ .alt = true } }));
    try testing.expect(bar.options.match_case);
    _ = try bar.handleKey(.{ .code = .tab });
    _ = try bar.handleKey(.{ .code = .{ .char = 'b' } });
    try testing.expectEqualStrings("b", other.text());
    _ = bar.takeAction();
    _ = try bar.handleKey(.{ .code = .enter });
    try testing.expectEqual(.replace, bar.takeAction().?);

    bar.matches = 12;
    bar.match = 2;
    try expectRender(testing.allocator, 44, 2, bar,
        \\Find    a            Aa W .*  3/12
        \\Replace b            [Replace] [All]
    );
    const area: Rect = .init(0, 0, 44, 2);
    try testing.expect(bar.handleMouse(.{ .col = 24, .row = 0, .button = .left, .action = .press }, area));
    try testing.expect(bar.options.whole_word);
    try testing.expect(bar.handleMouse(.{ .col = 32, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(.replace_all, bar.takeAction().?);
}

test "every size" {
    var query: TextInput = .init(testing.allocator);
    defer query.deinit();
    try query.setText("soup");
    for (0..48) |w| for (0..3) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        const bar: FindReplaceBar = .{ .query = &query, .replacement = &query };
        bar.render(buf.area, &buf);
        _ = bar.cursorPosition(buf.area);
    };
}
