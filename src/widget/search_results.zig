//! `SearchResults`: the matches of a search in many files, each with its
//! line, and what replacing would make of it.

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
pub const SearchHit = struct {
    line: usize,
    text: []const u8,
    /// Bytes of `text` that match, from and up to.
    start: usize,
    end: usize,
};

pub const SearchFile = struct {
    path: []const u8,
    items: []const SearchHit,
};

pub const SearchResults = struct {
    files: []const SearchFile = &.{},
    /// Which files are folded, one for each. The caller's memory.
    folded: []bool = &.{},
    /// Shows each line as it would be after replacing the match with this.
    replacement: ?[]const u8 = null,
    /// Counts the visible rows, with those of the files.
    selected: usize = 0,
    offset: usize = 0,
    opened: ?rows.Place = null,
    focused: bool = true,
    empty_text: []const u8 = "No results",
    style: Style = .{},
    path_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    match_style: Style = Style.default.withFg(.yellow).withBold(),
    removed_style: Style = .{ .fg = .red, .mods = .{ .crossed_out = true } },
    added_style: Style = Style.default.withFg(.green).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The file and the match to go to, once.
    pub fn takeOpened(self: *SearchResults) ?rows.Place {
        defer self.opened = null;
        return self.opened;
    }

    pub fn count(self: SearchResults) usize {
        var n: usize = 0;
        for (self.files) |file| n += file.items.len;
        return n;
    }

    fn activate(self: *SearchResults, row: usize, height: u16) void {
        const place = rows.placeAt(self.files, self.folded, row) orelse return;
        if (place.item != null) self.opened = place else _ = rows.fold(self, self.files, self.folded, row, null, height);
    }

    /// The arrow and paging keys move, Left and Right fold a file, and Enter
    /// opens a match or folds a file.
    pub fn handleKey(self: *SearchResults, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const total = rows.groupedTotal(self.files, self.folded);
        if (total == 0) return false;
        const at = @min(self.selected, total - 1);
        switch (key.code) {
            .left => return rows.fold(self, self.files, self.folded, at, true, area.height),
            .right => return rows.fold(self, self.files, self.folded, at, false, area.height),
            .enter => self.activate(at, area.height),
            else => return rows.handleKey(self, key, total, area.height),
        }
        return true;
    }

    /// A click opens a match or folds a file, and the wheel scrolls.
    pub fn handleMouse(self: *SearchResults, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, area, rows.groupedTotal(self.files, self.folded))) {
            .none => return false,
            .scrolled => {},
            .row => |row| self.activate(row, area.height),
        }
        return true;
    }

    pub fn render(self: SearchResults, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const total = rows.groupedTotal(self.files, self.folded);
        if (total == 0) return rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
        const v = rows.viewport(self, total, area.height);
        for (v.offset..@min(v.offset + area.height, total), 0..) |i, k| {
            const place = rows.placeAt(self.files, self.folded, i) orelse return;
            const base = if (self.focused and i == @min(self.selected, total - 1)) self.selected_style.over(self.style) else self.style;
            const row = rows.rowRect(area, k);
            buf.fill(row, " ", base);
            const file = self.files[place.group];
            var scratch: [32]u8 = undefined;
            if (place.item) |item| {
                const hit = file.items[item];
                var rest = rows.left(row, "  ", base, buf);
                const number = std.fmt.bufPrint(&scratch, "{d:>4} ", .{hit.line}) catch unreachable;
                rest = rows.left(rest, number, self.meta_style.over(base), buf);
                self.renderHit(hit, rest, base, buf);
            } else {
                var rest = rows.left(row, if (rows.isFolded(self.folded, place.group)) "▸ " else "▾ ", self.meta_style.over(base), buf);
                const n = std.fmt.bufPrint(&scratch, "{d}", .{file.items.len}) catch unreachable;
                rest = rows.right(rest, n, 8, self.meta_style.over(base), buf);
                rows.cut(rest, file.path, self.path_style.over(base), buf);
            }
        }
    }

    fn renderHit(self: SearchResults, hit: SearchHit, row: Rect, base: Style, buf: *Buffer) void {
        const line = std.mem.trimEnd(u8, hit.text, "\r\n");
        const start = @min(hit.start, line.len);
        const end = std.math.clamp(hit.end, start, line.len);
        // Blanks before the line say nothing here.
        const indent = @min(line.len - std.mem.trimStart(u8, line, " \t").len, start);
        const shown = text.width(line[start..end]) +| text.width(self.replacement orelse "");
        var before = line[indent..start];
        var rest = row;
        if (text.width(before) +| shown > row.width and before.len > 0) {
            // The match matters more than what is before it.
            const room = @min(row.width -| shown -| 1, row.width / 3);
            var from = before.len;
            while (from > 0) {
                const previous = text.prevBoundary(before, from);
                if (text.width(before[previous..]) > room) break;
                from = previous;
            }
            before = before[from..];
            rest = rows.left(rest, "…", self.meta_style.over(base), buf);
        }
        rest = rows.left(rest, before, base, buf);
        const found = if (self.replacement != null) self.removed_style else self.match_style;
        rest = rows.left(rest, line[start..end], found.over(base), buf);
        if (self.replacement) |new| rest = rows.left(rest, new, self.added_style.over(base), buf);
        rows.cut(rest, line[end..], base, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const files = [_]SearchFile{
    .{ .path = "soup.zig", .items = &.{
        .{ .line = 4, .text = "    const pot = 1;", .start = 10, .end = 13 },
        .{ .line = 12, .text = "if (the_kitchen_is_open) use(pot);", .start = 29, .end = 32 },
    } },
    .{ .path = "tea.zig", .items = &.{.{ .line = 1, .text = "pot", .start = 0, .end = 3 }} },
};

test "matches stay in sight, with what replaces them" {
    var folded = [_]bool{ false, true };
    var results: SearchResults = .{ .files = &files, .folded = &folded };
    try testing.expectEqual(3, results.count());
    try expectRender(testing.allocator, 26, 4, results,
        \\▾ soup.zig               2
        \\     4 const pot = 1;
        \\    12 …) use(pot);
        \\▸ tea.zig                1
    );
    results.replacement = "pan";
    try expectRender(testing.allocator, 26, 2, results, "▾ soup.zig               2\n     4 const potpan = 1;");
}

test "opening and folding" {
    var folded = [_]bool{ false, false };
    var results: SearchResults = .{ .files = &files, .folded = &folded };
    const area: Rect = .init(0, 0, 26, 3);
    try testing.expect(results.handleKey(.{ .code = .end }, area));
    try testing.expect(results.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(rows.Place{ .group = 1, .item = 0 }, results.takeOpened().?);
    try testing.expect(results.handleKey(.{ .code = .left }, area));
    try testing.expect(folded[1]);
    try testing.expect(results.handleMouse(.{ .col = 0, .row = 0, .button = .none, .action = .scroll_up }, area));
    try testing.expectEqual(0, results.offset);
}

test "every size and matches outside of the line" {
    const odd = [_]SearchFile{.{ .path = "a", .items = &.{.{ .line = 1, .text = "ab", .start = 7, .end = 3 }} }} ++ files;
    for (0..30) |w| for (0..6) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        (SearchResults{ .files = &odd, .replacement = "x" }).render(buf.area, &buf);
    };
}
