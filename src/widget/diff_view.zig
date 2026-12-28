//! `DiffView`: a unified diff, as git writes it, in one column or side by
//! side, with the changed words marked.
//!
//! `diff.unified` makes one from two texts.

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

pub const DiffView = struct {
    /// The diff. Lines outside hunks are drawn as they are.
    content: []const u8,
    mode: enum { unified, split } = .unified,
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    /// Mark what changed within a line.
    words: bool = true,
    line_numbers: bool = true,
    scroll: usize = 0,
    scroll_x: usize = 0,
    tab_width: u16 = 4,
    focused: bool = true,
    style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    added_match_style: Style = Style.default.withReverse(),
    removed_match_style: Style = Style.default.withReverse(),
    hunk_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withBold(),
    gutter_style: Style = Style.default.withDim(),

    pub fn rowCount(self: DiffView) usize {
        var rows = self.iterate();
        var n: usize = 0;
        while (rows.next()) |_| n += 1;
        return n;
    }

    fn iterate(self: DiffView) Rows {
        return .{ .reader = .{ .content = self.content }, .split = self.mode == .split };
    }

    fn view(self: DiffView, area: Rect) Viewport {
        return .{ .total = self.rowCount(), .height = area.height, .offset = self.scroll };
    }

    /// The row of the next hunk after `row`, or the one before it.
    pub fn findHunk(self: DiffView, row: usize, direction: enum { next, previous }) ?usize {
        var rows = self.iterate();
        var found: ?usize = null;
        var i: usize = 0;
        while (rows.next()) |r| : (i += 1) {
            if (r.kind != .hunk) continue;
            if (direction == .next and i > row) return i;
            if (direction == .previous and i < row) found = i;
        }
        return found;
    }

    /// Up, Down, paging, Home and End scroll, Left and Right go sideways,
    /// and n and p jump between hunks. Returns whether the key was consumed.
    pub fn handleKey(self: *DiffView, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        if (key.is(.left)) {
            self.scroll_x -|= self.tab_width;
        } else if (key.is(.right)) {
            self.scroll_x +|= self.tab_width;
        } else if (key.matches('n', .{}) or key.matches('p', .{})) {
            const to = self.findHunk(self.scroll, if (key.matches('n', .{})) .next else .previous);
            self.scroll = @min(to orelse self.scroll, self.view(area).maxOffset());
        } else self.scroll = self.view(area).scrolled(Viewport.Move.fromKey(key) orelse return false);
        return true;
    }

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *DiffView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        self.scroll = event.scrolled(self.scroll, self.view(area).maxOffset()) orelse return false;
        return true;
    }

    pub fn render(self: DiffView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const digits = self.numberWidth();
        var rows = self.iterate();
        var i: usize = 0;
        while (rows.next()) |row| : (i += 1) {
            if (i < self.scroll) continue;
            if (i - self.scroll >= area.height) return;
            const line: Rect = .init(area.x, area.y + @as(u16, @intCast(i - self.scroll)), area.width, 1);
            switch (row.kind) {
                .meta, .hunk => {
                    var state: u32 = 0;
                    const st = if (row.kind == .hunk) self.hunk_style else self.meta_style;
                    syntax.draw(buf, line, row.left.?.text, &state, .{ .style = st.over(self.style), .tab_width = self.tab_width });
                },
                else => if (self.mode == .split) {
                    const half = (area.width - 1) / 2;
                    self.renderSide(.init(line.x, line.y, half, 1), row.left, row.right, digits, false, buf);
                    _ = buf.setCell(line.x + half, line.y, "│", self.gutter_style);
                    self.renderSide(.init(line.x + half + 1, line.y, area.width - half - 1, 1), row.right, row.left, digits, true, buf);
                } else {
                    const main = if (row.kind == .added) row.right else row.left;
                    self.renderSide(line, main, if (row.kind == .added) row.left else row.right, digits, row.kind == .added, buf);
                },
            }
        }
    }

    fn numberWidth(self: DiffView) u16 {
        if (!self.line_numbers) return 0;
        var reader: Reader = .{ .content = self.content };
        var largest: usize = 0;
        while (reader.next()) |line| largest = @max(largest, line.old, line.new);
        return @intCast(std.fmt.count("{d}", .{largest}));
    }

    /// Draws one line of code. `other` is the line it replaces, or is
    /// replaced by.
    fn renderSide(self: DiffView, area: Rect, line: ?Line, other: ?Line, digits: u16, is_new: bool, buf: *Buffer) void {
        const l = line orelse return;
        var x = area.x;
        if (digits > 0) {
            // Unified rows have both numbers, one of them blank for changes.
            const columns: []const ?usize = if (self.mode == .split)
                &.{if (is_new) l.new else l.old}
            else
                &.{ if (l.kind == .added) null else l.old, if (l.kind == .removed) null else l.new };
            for (columns) |number| {
                var storage: [20]u8 = undefined;
                const shown = if (number) |n| std.fmt.bufPrint(&storage, "{d}", .{n}) catch unreachable else "";
                _ = buf.setString(x + digits - @as(u16, @intCast(shown.len)), area.y, shown, area.right() -| x, self.gutter_style);
                x = @min(x + digits + 1, area.right());
            }
        }
        const own = switch (l.kind) {
            .added => self.added_style,
            .removed => self.removed_style,
            else => Style.default,
        };
        const st = own.over(self.style);
        const room: Rect = .init(x, area.y, area.right() - x, 1);
        if (own.bg != .default) buf.fill(room, " ", st);
        x = buf.setString(x, area.y, switch (l.kind) {
            .added => "+",
            .removed => "-",
            else => " ",
        }, room.width, st);

        const pair = if (self.words and l.kind != .context) other else null;
        var state: u32 = 0;
        syntax.draw(buf, .init(x, area.y, area.right() - x, 1), l.text, &state, .{
            .language = self.language,
            .colors = self.colors,
            .style = st,
            .skip = self.scroll_x,
            .tab_width = self.tab_width,
            .mark = if (pair) |o| changedPart(l.text, o.text) else null,
            .mark_style = if (l.kind == .added) self.added_match_style else self.removed_match_style,
        });
    }

    /// The bytes of `a` that are not in `b`, in whole words. Null when they
    /// have too little in common for that to help.
    fn changedPart(a: []const u8, b: []const u8) ?[2]usize {
        const shorter = @min(a.len, b.len);
        var from: usize = 0;
        while (from < shorter and a[from] == b[from]) from += 1;
        var tail: usize = 0;
        while (tail < shorter - from and a[a.len - 1 - tail] == b[b.len - 1 - tail]) tail += 1;
        while (from > 0 and isWord(a[from - 1]) and (cutsWord(a, from) or cutsWord(b, from))) from -= 1;
        while (tail > 0 and isWord(a[a.len - tail]) and (cutsWord(a, a.len - tail) or cutsWord(b, b.len - tail))) tail -= 1;
        const common = std.mem.trim(u8, a[0..from], " \t").len + std.mem.trim(u8, a[a.len - tail ..], " \t").len;
        return if (common * 4 >= std.mem.trim(u8, a, " \t").len) .{ from, a.len - tail } else null;
    }

    fn cutsWord(line: []const u8, at: usize) bool {
        return at > 0 and at < line.len and isWord(line[at - 1]) and isWord(line[at]);
    }

    fn isWord(b: u8) bool {
        return std.ascii.isAlphanumeric(b) or b == '_' or b >= 0x80;
    }
};

const Line = struct {
    kind: enum { meta, hunk, context, removed, added },
    text: []const u8,
    /// Line numbers, 0 outside hunks.
    old: usize = 0,
    new: usize = 0,

    fn isChange(self: Line) bool {
        return self.kind == .removed or self.kind == .added;
    }
};

/// Reads a diff line by line. Copy it to look ahead.
const Reader = struct {
    content: []const u8,
    at: usize = 0,
    old: usize = 0,
    new: usize = 0,
    old_left: usize = 0,
    new_left: usize = 0,

    fn next(self: *Reader) ?Line {
        while (self.at < self.content.len) {
            const end = std.mem.indexOfScalarPos(u8, self.content, self.at, '\n') orelse self.content.len;
            const line = self.content[self.at..end];
            self.at = end + 1;
            // "\ No newline at end of file"
            if (std.mem.startsWith(u8, line, "\\")) continue;
            if (self.old_left > 0 or self.new_left > 0) {
                const text_part = if (line.len > 0) line[1..] else "";
                switch (if (line.len > 0) line[0] else ' ') {
                    ' ' => return self.take(.{ .kind = .context, .text = text_part, .old = self.old, .new = self.new }),
                    '-' => return self.take(.{ .kind = .removed, .text = text_part, .old = self.old }),
                    '+' => return self.take(.{ .kind = .added, .text = text_part, .new = self.new }),
                    else => {
                        self.old_left = 0;
                        self.new_left = 0;
                    },
                }
            }
            if (std.mem.startsWith(u8, line, "@@ -") and self.readHeader(line)) return .{ .kind = .hunk, .text = line };
            return .{ .kind = .meta, .text = line };
        }
        return null;
    }

    fn take(self: *Reader, line: Line) Line {
        if (line.kind != .added) {
            self.old +|= 1;
            self.old_left -|= 1;
        }
        if (line.kind != .removed) {
            self.new +|= 1;
            self.new_left -|= 1;
        }
        return line;
    }

    /// `@@ -start,count +start,count @@`, where a count of 1 may be missing.
    fn readHeader(self: *Reader, line: []const u8) bool {
        var parts = std.mem.tokenizeScalar(u8, line, ' ');
        _ = parts.next();
        const old = range(parts.next() orelse return false, '-') orelse return false;
        const new = range(parts.next() orelse return false, '+') orelse return false;
        self.old, self.old_left = old;
        self.new, self.new_left = new;
        return true;
    }

    fn range(part: []const u8, sign: u8) ?[2]usize {
        if (part.len < 2 or part[0] != sign) return null;
        var numbers = std.mem.splitScalar(u8, part[1..], ',');
        const start = std.fmt.parseInt(usize, numbers.next().?, 10) catch return null;
        const count = if (numbers.next()) |n| std.fmt.parseInt(usize, n, 10) catch return null else 1;
        return .{ start, count };
    }
};

/// Lays the lines out in rows, pairing removed lines with the added ones
/// that follow.
const Rows = struct {
    reader: Reader,
    split: bool,
    removed: Reader = .{ .content = "" },
    added: Reader = .{ .content = "" },
    /// The start of the removed lines, for the second pass of a unified run.
    start: Reader = .{ .content = "" },
    n_removed: usize = 0,
    n_added: usize = 0,
    i: usize = 0,

    const Row = struct { kind: @FieldType(Line, "kind"), left: ?Line = null, right: ?Line = null };

    fn next(self: *Rows) ?Row {
        const total = if (self.split) @max(self.n_removed, self.n_added) else self.n_removed + self.n_added;
        if (self.i < total) {
            defer self.i += 1;
            if (self.split) return .{
                .kind = .context,
                .left = if (self.i < self.n_removed) self.removed.next() else null,
                .right = if (self.i < self.n_added) self.added.next() else null,
            };
            if (self.i < self.n_removed) {
                var partner = self.added;
                defer self.added = partner;
                return .{ .kind = .removed, .left = self.removed.next(), .right = if (self.i < self.n_added) partner.next() else null };
            }
            if (self.i == self.n_removed) {
                // Second pass: back to both starts.
                self.removed = self.start;
                self.added = self.start;
                for (0..self.n_removed) |_| _ = self.added.next();
            }
            return .{ .kind = .added, .left = if (self.i - self.n_removed < self.n_removed) self.removed.next() else null, .right = self.added.next() };
        }

        const before = self.reader;
        const line = self.reader.next() orelse return null;
        if (!line.isChange()) return .{ .kind = line.kind, .left = line, .right = line };
        self.start = before;
        self.removed = before;
        self.reader = before;
        self.n_removed = self.skip(.removed);
        self.added = self.reader;
        self.n_added = self.skip(.added);
        self.i = 0;
        return self.next();
    }

    fn skip(self: *Rows, kind: @FieldType(Line, "kind")) usize {
        var n: usize = 0;
        while (true) : (n += 1) {
            var ahead = self.reader;
            const line = ahead.next() orelse return n;
            if (line.kind != kind) return n;
            self.reader = ahead;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample =
    \\--- a/menu
    \\+++ b/menu
    \\@@ -8,4 +8,4 @@ fn menu
    \\ soup
    \\-ramen 12
    \\--- old
    \\+ramen 14
    \\\ No newline at end of file
    \\+pho
    \\ tea
    \\
;

test "one column, with changed words marked" {
    const view: DiffView = .{ .content = sample };
    try expectRender(testing.allocator, 24, 9, view,
        \\--- a/menu
        \\+++ b/menu
        \\@@ -8,4 +8,4 @@ fn menu
        \\ 8  8  soup
        \\ 9    -ramen 12
        \\10    --- old
        \\    9 +ramen 14
        \\   10 +pho
        \\11 11  tea
    );
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 24, 9));
    defer buf.deinit();
    view.render(buf.area, &buf);
    for ([_]u16{ 4, 6 }) |y| {
        try testing.expect(!buf.getCell(12, y).style.mods.reverse);
        try testing.expect(buf.getCell(13, y).style.mods.reverse);
    }
    try testing.expect(!buf.getCell(8, 7).style.mods.reverse);
}

test "side by side, and jumping between hunks" {
    var view: DiffView = .{ .content = sample ++ "@@ -20 +20 @@\n-x\n", .mode = .split, .scroll = 3 };
    const area: Rect = .init(0, 0, 27, 3);
    try expectRender(testing.allocator, 27, 3, view,
        \\ 8  soup     │ 8  soup
        \\ 9 -ramen 12 │ 9 +ramen 14
        \\10 --- old   │10 +pho
    );
    try testing.expectEqual(9, view.rowCount());
    try testing.expect(view.handleKey(.{ .code = .{ .char = 'n' } }, area));
    try testing.expectEqual(6, view.scroll);
    _ = view.handleKey(.{ .code = .{ .char = 'p' } }, area);
    try testing.expectEqual(2, view.scroll);
}

test "odd input and small areas" {
    for ([_][]const u8{ "", "@@ -1 +1 @@", "@@ -1,9 +1,9 @@\n-\n+\n\nzz", "@@ -x +1 @@\n-a", sample }) |content| {
        for (0..9) |w| for ([_]@FieldType(DiffView, "mode"){ .unified, .split }) |mode| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), 5));
            defer buf.deinit();
            (DiffView{ .content = content, .mode = mode }).render(buf.area, &buf);
        };
    }
}
