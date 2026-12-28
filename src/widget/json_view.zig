//! `JsonView`: a JSON document as a tree that folds.
//!
//! It reads the source again for each frame and allocates nothing. Several
//! documents after each other, as in JSON Lines, work too.

const syntax = @import("../syntax.zig");
const Viewport = @import("../viewport.zig").Viewport;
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

pub const JsonView = struct {
    content: []const u8,
    /// Selected row, among the visible ones.
    selected: usize = 0,
    offset: usize = 0,
    /// Objects and arrays above this depth start open.
    open_depth: u16 = 1,
    /// Where those that were opened or closed by hand start in `content`.
    toggled: [max_toggled]usize = undefined,
    n_toggled: usize = 0,
    focused: bool = true,
    indent: u16 = 2,
    colors: syntax.Colors = .{},
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    marker_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",

    /// Most values that can differ from `open_depth`.
    pub const max_toggled = 256;
    /// Values nested deeper than this stay closed.
    pub const max_depth = 64;

    fn isOpen(self: *const JsonView, at: usize, depth: usize) bool {
        if (depth + 1 >= max_depth) return false;
        const flipped = std.mem.indexOfScalar(usize, self.toggled[0..self.n_toggled], at) != null;
        return (depth < self.open_depth) != flipped;
    }

    fn flip(self: *JsonView, at: usize) void {
        if (std.mem.indexOfScalar(usize, self.toggled[0..self.n_toggled], at)) |i| {
            self.n_toggled -= 1;
            self.toggled[i] = self.toggled[self.n_toggled];
        } else if (self.n_toggled < max_toggled) {
            self.toggled[self.n_toggled] = at;
            self.n_toggled += 1;
        }
    }

    /// Opens everything down to a depth, and closes the rest.
    pub fn openTo(self: *JsonView, depth: u16) void {
        self.open_depth = depth;
        self.n_toggled = 0;
        self.selected = @min(self.selected, self.rowCount() -| 1);
    }

    pub fn rowCount(self: *const JsonView) usize {
        var walker: Walker = .{ .view = self };
        var n: usize = 0;
        while (walker.next()) |_| n += 1;
        return n;
    }

    fn rowAt(self: *const JsonView, index: usize) ?Row {
        var walker: Walker = .{ .view = self };
        for (0..index) |_| _ = walker.next() orelse return null;
        return walker.next();
    }

    /// The source of the selected value, to copy it.
    pub fn selectedValue(self: *const JsonView) ?[]const u8 {
        const row = self.rowAt(self.selected) orelse return null;
        if (row.kind == .invalid) return null;
        return if (row.isContainer()) self.content[row.at..skipValue(self.content, row.at)] else row.text;
    }

    /// The way to the selected value, such as `$.items[2].name`, in `out`.
    /// Cut off when it does not fit.
    pub fn path(self: *const JsonView, out: []u8) []const u8 {
        var walker: Walker = .{ .view = self };
        for (0..self.selected) |_| _ = walker.next() orelse return "";
        const depth_before = walker.depth;
        const row = walker.next() orelse return "";
        var w: std.Io.Writer = .fixed(out);
        writePath(&w, walker.levels[0..@max(@min(row.depth, walker.depth), @min(row.depth, depth_before))], row) catch {};
        return w.buffered();
    }

    fn writePath(w: *std.Io.Writer, levels: []const Level, row: Row) !void {
        try w.writeAll("$");
        // The first level is the document itself.
        for (levels[@min(1, levels.len)..]) |level| try writeStep(w, level.key, level.index);
        if (row.depth > 0) try writeStep(w, row.key, row.index);
    }

    fn writeStep(w: *std.Io.Writer, key: ?[]const u8, index: usize) !void {
        const name = key orelse return w.print("[{d}]", .{index});
        const simple = name.len > 0 and !std.ascii.isDigit(name[0]) and for (name) |b| {
            if (!std.ascii.isAlphanumeric(b) and b != '_') break false;
        } else true;
        if (simple) try w.print(".{s}", .{name}) else try w.print("[\"{s}\"]", .{name});
    }

    fn view(self: *const JsonView, height: u16) Viewport {
        return .{ .total = self.rowCount(), .height = height, .offset = self.offset };
    }

    pub fn scrollToSelected(self: *JsonView, height: u16) void {
        self.offset = self.view(height).reveal(self.selected);
    }

    /// Up, Down, paging, Home and End move. Right opens a value, then goes
    /// into it. Left closes it, then goes to the one around it. Enter and
    /// Space open or close. Returns whether the key was consumed.
    pub fn handleKey(self: *JsonView, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        if (Viewport.Move.fromKey(key)) |move| {
            self.selected = self.view(area.height).moved(self.selected, move);
        } else {
            const row = self.rowAt(self.selected) orelse return false;
            if (key.is(.right)) {
                if (row.isContainer() and !row.open) self.flip(row.at) else if (row.open) self.selected = @min(self.selected +| 1, self.rowCount() - 1);
            } else if (key.is(.left)) {
                if (row.open) self.flip(row.at) else self.selected = self.parentOf(self.selected, row.depth);
            } else if (key.is(.enter) or key.matches(' ', .{})) {
                if (!row.isContainer()) return false;
                self.flip(row.at);
            } else return false;
        }
        self.scrollToSelected(area.height);
        return true;
    }

    fn parentOf(self: *const JsonView, index: usize, depth: usize) usize {
        var walker: Walker = .{ .view = self };
        var parent = index;
        for (0..index) |i| {
            const row = walker.next() orelse break;
            if (row.depth < depth) parent = i;
        }
        // The last one that is less deep is the one around it.
        return parent;
    }

    /// A left press selects, on the symbol also opens or closes, and the
    /// wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *JsonView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const window = self.view(area.height);
        if (event.scrolled(self.offset, window.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        self.selected = window.rowAt(area, event.position()) orelse return false;
        const row = self.rowAt(self.selected).?;
        const col = event.col - area.x;
        const x = row.depth * self.indent;
        if (row.isContainer() and col >= x and col < x + text.width(self.expanded_symbol)) self.flip(row.at);
        return true;
    }

    pub fn render(self: JsonView, area: Rect, buf: *Buffer) void {
        var walker: Walker = .{ .view = &self };
        for (0..self.offset) |_| _ = walker.next() orelse return;
        for (0..area.height) |i| {
            const row = walker.next() orelse return;
            self.renderRow(row, .init(area.x, area.y + @as(u16, @intCast(i)), area.width, 1), self.offset +| i == self.selected, buf);
        }
    }

    fn renderRow(self: JsonView, row: Row, area: Rect, is_selected: bool, buf: *Buffer) void {
        const base = if (is_selected) self.selected_style.over(self.style) else self.style;
        if (is_selected) buf.fill(area, " ", base);
        var x = area.x + @as(u16, @intCast(@min(row.depth * self.indent, area.width)));
        const put = struct {
            fn put(b: *Buffer, a: Rect, at: *u16, s: []const u8, st: Style) void {
                at.* = b.setString(at.*, a.y, s, a.right() - at.*, st);
            }
        }.put;
        // One solid bar for the selected row, without the colors.
        const colors: syntax.Colors = if (is_selected) .{ .key = .{}, .string = .{}, .number = .{}, .keyword = .{} } else self.colors;
        const symbol = if (!row.isContainer()) "  " else if (row.open) self.expanded_symbol else self.collapsed_symbol;
        put(buf, area, &x, symbol, self.marker_style.over(base));
        var scratch: [48]u8 = undefined;
        if (row.key) |name| {
            put(buf, area, &x, name, colors.key.over(base));
            put(buf, area, &x, ": ", colors.punctuation.over(base));
        } else if (row.depth > 0 and row.kind != .invalid) {
            put(buf, area, &x, std.fmt.bufPrint(&scratch, "{d}: ", .{row.index}) catch unreachable, self.marker_style.over(base));
        }
        switch (row.kind) {
            .object, .array => {
                const n = childCount(self.content, row.at);
                const shown = if (row.kind == .object) std.fmt.bufPrint(&scratch, "{{{d}}}", .{n}) else std.fmt.bufPrint(&scratch, "[{d}]", .{n});
                put(buf, area, &x, shown catch unreachable, self.marker_style.over(base));
            },
            .string => put(buf, area, &x, row.text, colors.string.over(base)),
            .number => put(buf, area, &x, row.text, colors.number.over(base)),
            .literal => put(buf, area, &x, row.text, colors.keyword.over(base)),
            .invalid => {
                const line = std.mem.count(u8, self.content[0..@min(row.at, self.content.len)], "\n") + 1;
                put(buf, area, &x, std.fmt.bufPrint(&scratch, "invalid JSON on line {d}", .{line}) catch unreachable, self.error_style.over(base));
            },
        }
    }
};

const Row = struct {
    depth: usize,
    /// Name in the object around it, as written, without quotes.
    key: ?[]const u8 = null,
    /// Place in the object or array around it.
    index: usize = 0,
    /// Where the value starts.
    at: usize,
    kind: enum { object, array, string, number, literal, invalid },
    text: []const u8 = "",
    open: bool = false,

    fn isContainer(self: Row) bool {
        return self.kind == .object or self.kind == .array;
    }
};

/// An object or array that the walker is inside of.
const Level = struct { is_object: bool, next: usize = 0, key: ?[]const u8, index: usize };

/// Goes through the visible values.
const Walker = struct {
    view: *const JsonView,
    at: usize = 0,
    depth: usize = 0,
    levels: [JsonView.max_depth]Level = undefined,
    failed: bool = false,

    fn next(self: *Walker) ?Row {
        const src = self.view.content;
        if (self.failed) return null;
        while (true) {
            self.at = skipBlanks(src, self.at);
            if (self.depth == 0) return if (self.at < src.len) self.value(null, 0) else null;
            const level = &self.levels[self.depth - 1];
            if (self.at >= src.len) return self.fail();
            if (src[self.at] == @as(u8, if (level.is_object) '}' else ']')) {
                self.at += 1;
                self.depth -= 1;
                continue;
            }
            if (level.next > 0) {
                if (src[self.at] != ',') return self.fail();
                self.at = skipBlanks(src, self.at + 1);
            }
            var key: ?[]const u8 = null;
            if (level.is_object) {
                const end = stringEnd(src, self.at) orelse return self.fail();
                key = src[self.at + 1 .. end - 1];
                self.at = skipBlanks(src, end);
                if (self.at >= src.len or src[self.at] != ':') return self.fail();
                self.at = skipBlanks(src, self.at + 1);
            }
            level.next += 1;
            return self.value(key, level.next - 1);
        }
    }

    fn fail(self: *Walker) Row {
        self.failed = true;
        return .{ .depth = self.depth, .at = self.at, .kind = .invalid };
    }

    fn value(self: *Walker, key: ?[]const u8, index: usize) Row {
        const src = self.view.content;
        const start = self.at;
        var row: Row = .{ .depth = self.depth, .key = key, .index = index, .at = start, .kind = .literal };
        if (start >= src.len) return self.fail();
        switch (src[start]) {
            '{', '[' => {
                row.kind = if (src[start] == '{') .object else .array;
                row.open = self.view.isOpen(start, self.depth);
                if (row.open) {
                    self.levels[self.depth] = .{ .is_object = row.kind == .object, .key = key, .index = index };
                    self.depth += 1;
                    self.at += 1;
                } else self.at = skipValue(src, start);
                return row;
            },
            '"' => {
                self.at = stringEnd(src, start) orelse return self.fail();
                row.kind = .string;
            },
            '-', '0'...'9' => {
                self.at = wordEnd(src, start + 1);
                row.kind = .number;
            },
            else => {
                self.at = wordEnd(src, start);
                const known = for ([_][]const u8{ "true", "false", "null" }) |word| {
                    if (std.mem.eql(u8, src[start..self.at], word)) break true;
                } else false;
                if (!known) {
                    self.at = start;
                    return self.fail();
                }
            },
        }
        row.text = src[start..self.at];
        return row;
    }
};

fn skipBlanks(src: []const u8, from: usize) usize {
    return std.mem.indexOfNonePos(u8, src, from, " \t\r\n") orelse src.len;
}

fn wordEnd(src: []const u8, from: usize) usize {
    return std.mem.indexOfAnyPos(u8, src, from, " \t\r\n,]}:[{\"") orelse src.len;
}

/// Behind the closing quote of the string at `from`.
fn stringEnd(src: []const u8, from: usize) ?usize {
    if (from >= src.len or src[from] != '"') return null;
    var i = from + 1;
    while (i < src.len) : (i += 1) {
        if (src[i] == '\\') i += 1 else if (src[i] == '"') return i + 1;
    }
    return null;
}

/// Behind the object or array at `from`.
fn skipValue(src: []const u8, from: usize) usize {
    var depth: usize = 0;
    var i = from;
    while (i < src.len) switch (src[i]) {
        '"' => i = stringEnd(src, i) orelse return src.len,
        '{', '[' => {
            depth += 1;
            i += 1;
        },
        '}', ']' => {
            depth -= 1;
            i += 1;
            if (depth == 0) return i;
        },
        else => i += 1,
    };
    return src.len;
}

fn childCount(src: []const u8, from: usize) usize {
    var depth: usize = 0;
    var n: usize = 0;
    var i = from;
    while (i < src.len) switch (src[i]) {
        '"' => {
            n = @max(n, 1);
            i = stringEnd(src, i) orelse return n;
        },
        '{', '[' => {
            if (depth > 0) n = @max(n, 1);
            depth += 1;
            i += 1;
        },
        '}', ']' => {
            depth -= 1;
            i += 1;
            if (depth == 0) return n;
        },
        ',' => {
            if (depth == 1) n += 1;
            i += 1;
        },
        ' ', '\t', '\r', '\n' => i += 1,
        else => {
            n = @max(n, 1);
            i += 1;
        },
    };
    return n;
}

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample =
    \\{"id": 42, "paid": true, "items": [{"dish": "Ramen, large", "n": 2}, []], "a b": {"c": null}}
;

test "values fold and unfold" {
    var view: JsonView = .{ .content = sample };
    const area: Rect = .init(0, 0, 26, 8);
    try expectRender(testing.allocator, 26, 8, view,
        \\▾ {4}
        \\    id: 42
        \\    paid: true
        \\  ▸ items: [2]
        \\  ▸ a b: {1}
    );
    view.selected = 3;
    _ = view.handleKey(.{ .code = .right }, area);
    _ = view.handleKey(.{ .code = .right }, area);
    _ = view.handleKey(.{ .code = .enter }, area);
    try expectRender(testing.allocator, 26, 8, view,
        \\▾ {4}
        \\    id: 42
        \\    paid: true
        \\  ▾ items: [2]
        \\    ▾ 0: {2}
        \\        dish: "Ramen, larg
        \\        n: 2
        \\    ▸ 1: [0]
    );
    _ = view.handleKey(.{ .code = .down }, area);
    var out: [64]u8 = undefined;
    try testing.expectEqualStrings("$.items[0].dish", view.path(&out));
    try testing.expectEqualStrings("\"Ramen, large\"", view.selectedValue().?);
    _ = view.handleKey(.{ .code = .left }, area);
    try testing.expectEqualStrings("$.items[0]", view.path(&out));
    try testing.expectEqualStrings("{\"dish\": \"Ramen, large\", \"n\": 2}", view.selectedValue().?);
    _ = view.handleKey(.{ .code = .end }, area);
    try testing.expectEqualStrings("$[\"a b\"]", view.path(&out));
    try testing.expectEqualStrings("$[\"a", view.path(out[0..4]));
    view.selected = 0;
    view.offset = 0;
    try testing.expectEqualStrings("$", view.path(&out));
    try testing.expect(view.handleMouse(.{ .col = 0, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(1, view.rowCount());
}

test "JSON Lines, and errors with their line" {
    try expectRender(testing.allocator, 24, 4, JsonView{ .content = "[1]\n[2]", .selected = 9 }, "▾ [1]\n    0: 1\n▾ [1]\n    0: 2");
    try expectRender(testing.allocator, 26, 4, JsonView{ .content = "[1,\n]", .selected = 9 }, "▾ [2]\n    0: 1\n    invalid JSON on line 2");
}

test "random input neither fails nor hangs" {
    var random: std.Random.DefaultPrng = .init(5);
    var source: [60]u8 = undefined;
    for (0..3000) |_| {
        for (&source) |*b| b.* = "{}[]\",:1 a\\n"[random.random().uintLessThan(usize, 12)];
        var view: JsonView = .{ .content = &source, .open_depth = 9 };
        var buf = try Buffer.init(testing.allocator, .init(0, 0, 12, 5));
        defer buf.deinit();
        var out: [16]u8 = undefined;
        for ([_]Key.Code{ .down, .right, .end, .left, .enter }) |code| {
            _ = view.handleKey(.{ .code = code }, buf.area);
            _ = view.path(&out);
            _ = view.selectedValue();
            view.render(buf.area, &buf);
        }
    }
}
