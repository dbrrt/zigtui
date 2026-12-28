//! The cell grid widgets draw into, plus double-buffer diffing.

const std = @import("std");
const bidi = @import("bidi.zig");
const style_mod = @import("style.zig");
const geometry = @import("geometry.zig");
const text_mod = @import("text.zig");

const Style = style_mod.Style;
const Rect = geometry.Rect;

/// A single terminal cell: one grapheme cluster plus a style.
pub const Cell = struct {
    /// UTF-8 bytes of the symbol.
    symbol: [max_symbol]u8 = [_]u8{' '} ++ [_]u8{0} ** (max_symbol - 1),
    /// Number of meaningful bytes in `symbol`.
    len: u5 = 1,
    /// Columns this cell occupies: 1 normally, 2 for wide glyphs, and 0
    /// for the placeholder cell sitting under the right half of a wide
    /// glyph. Zero-width cells are skipped when rendering.
    width: u2 = 1,
    style: Style = .{},
    /// Which link the cell belongs to, 0 for none. See `Buffer.setLink`.
    link: u32 = 0,

    /// Bytes a cell can hold: enough for a joined family of four. A longer
    /// cluster loses its last parts.
    pub const max_symbol = 28;

    pub const empty: Cell = .{};

    /// The placeholder occupying the second column of a wide glyph.
    pub const continuation: Cell = .{ .len = 0, .width = 0 };

    pub fn setSymbol(self: *Cell, utf8: []const u8) void {
        var n = utf8.len;
        while (n > max_symbol) n = text_mod.prevCodepoint(utf8, n);
        @memcpy(self.symbol[0..n], utf8[0..n]);
        self.len = @intCast(n);
    }

    pub fn bytes(self: *const Cell) []const u8 {
        return self.symbol[0..self.len];
    }

    /// The first codepoint.
    fn codepoint(self: *const Cell) u21 {
        const n = std.unicode.utf8ByteSequenceLength(self.symbol[0]) catch return ' ';
        return std.unicode.utf8Decode(self.symbol[0..n]) catch ' ';
    }

    pub fn eql(a: Cell, b: Cell) bool {
        return a.same(&b);
    }

    /// Without copying the cells: a frame compares every one.
    fn same(a: *const Cell, b: *const Cell) bool {
        if (a.len != b.len or a.width != b.width or a.link != b.link) return false;
        if (a.len > 0 and a.symbol[0] != b.symbol[0]) return false;
        if (a.len > 1 and !std.mem.eql(u8, a.bytes(), b.bytes())) return false;
        return a.style.eql(b.style);
    }
};

/// A rectangular grid of cells covering the whole terminal.
/// Widgets write into it via `setCell` / `setString`; the terminal
/// then diffs it against the previously drawn buffer.
pub const Buffer = struct {
    area: Rect,
    cells: []Cell,
    allocator: std.mem.Allocator,
    links: [max_links]Link = undefined,
    link_count: usize = 0,
    /// Widgets that move by themselves hold still.
    reduced_motion: bool = false,

    const Link = struct { id: u32, url: []const u8 };

    /// Different links in one frame. Further ones are drawn as plain text.
    pub const max_links = 128;

    pub fn init(allocator: std.mem.Allocator, area: Rect) !Buffer {
        const cells = try allocator.alloc(Cell, area.area());
        @memset(cells, Cell.empty);
        return .{ .area = area, .cells = cells, .allocator = allocator };
    }

    pub fn deinit(self: *Buffer) void {
        self.allocator.free(self.cells);
        self.* = undefined;
    }

    pub fn resize(self: *Buffer, area: Rect) !void {
        if (area.area() != self.area.area()) {
            self.cells = try self.allocator.realloc(self.cells, area.area());
        }
        self.area = area;
        self.reset();
    }

    /// Clears every cell back to the empty state.
    pub fn reset(self: *Buffer) void {
        @memset(self.cells, Cell.empty);
        self.link_count = 0;
    }

    /// Makes what is drawn in `area` a link, for terminals that know OSC 8.
    /// Draw first, then call this. `url` must stay valid until the frame is
    /// on screen.
    pub fn setLink(self: *Buffer, area: Rect, url: []const u8) void {
        if (url.len == 0) return;
        // A control byte would end the sequence it is sent in.
        for (url) |byte| if (byte < 0x20 or byte == 0x7f) return;
        const id = @max(1, @as(u32, @truncate(std.hash.Wyhash.hash(0, url))));
        if (self.linkUrl(id) == null) {
            if (self.link_count == max_links) return;
            self.links[self.link_count] = .{ .id = id, .url = url };
            self.link_count += 1;
        }
        const clipped = self.area.intersection(area);
        var y = clipped.y;
        while (y < clipped.bottom()) : (y += 1) {
            for (0..clipped.width) |i| self.getCell(clipped.x + @as(u16, @intCast(i)), y).link = id;
        }
    }

    /// The target of a cell's `link`.
    pub fn linkUrl(self: *const Buffer, id: u32) ?[]const u8 {
        for (self.links[0..self.link_count]) |link| {
            if (link.id == id) return link.url;
        }
        return null;
    }

    fn indexOf(self: *const Buffer, x: u16, y: u16) usize {
        std.debug.assert(self.area.contains(.{ .x = x, .y = y }));
        const row = @as(usize, y - self.area.y);
        const col = @as(usize, x - self.area.x);
        return row * self.area.width + col;
    }

    pub fn getCell(self: *const Buffer, x: u16, y: u16) *Cell {
        return &self.cells[self.indexOf(x, y)];
    }

    /// Sets one cell. Out-of-bounds writes are silently ignored so
    /// widgets can draw without bounds arithmetic everywhere.
    ///
    /// Returns the number of columns consumed (2 for a wide glyph), so
    /// callers advancing across a line know where the next cell starts.
    /// A wide glyph with no room for its second column is written as a
    /// space rather than overflowing into the next row.
    pub fn setCell(self: *Buffer, x: u16, y: u16, symbol: []const u8, style: Style) u16 {
        if (!self.area.contains(.{ .x = x, .y = y })) return 1;

        var it = text_mod.graphemes(symbol);
        const first = it.next();
        const w: u2 = if (first) |g| g.width else 0;
        return self.put(x, y, if (first) |g| g.bytes else "", w, style);
    }

    /// Writes one cluster whose width is known. (x, y) is in bounds.
    fn put(self: *Buffer, x: u16, y: u16, cluster: []const u8, w: u2, style: Style) u16 {
        // A bad byte must not reach the terminal as it is.
        const ascii = cluster.len == 1 and cluster[0] < 0x80;
        const symbol = if (ascii or std.unicode.utf8ValidateSlice(cluster)) cluster else "\u{fffd}";

        self.splitWide(x, y);
        if (w == 2 and x + 1 < self.area.right()) self.splitWide(x + 1, y);
        const cell = &self.cells[self.indexOf(x, y)];
        cell.link = 0;
        if (w == 2) {
            if (x + 1 >= self.area.right()) {
                // No room for the right half; don't leave a torn glyph.
                cell.* = .{ .style = style };
                return 1;
            }
            cell.setSymbol(symbol);
            cell.width = 2;
            cell.style = style;
            var tail = Cell.continuation;
            tail.style = style;
            self.cells[self.indexOf(x + 1, y)] = tail;
            return 2;
        }

        // Zero-width codepoints would render as an invisible cell that
        // never advances; treat them as a space so layout stays sane.
        if (w == 0) {
            cell.* = .{ .style = style };
            return 1;
        }

        cell.setSymbol(symbol);
        cell.width = 1;
        cell.style = style;
        return 1;
    }

    /// Writes a UTF-8 string starting at (x, y), clipped to `max_width`
    /// columns and to the buffer bounds. Returns the x position after
    /// the last written cell.
    pub fn setString(self: *Buffer, x: u16, y: u16, str: []const u8, max_width: u16, style: Style) u16 {
        const end = self.setStored(x, y, str, max_width, style);
        if (bidi.hasRtl(str)) self.orderLine(x, y, end -| x, null);
        return end;
    }

    /// Like `setString`, for a line drawn in several pieces: right-to-left
    /// text stays in the order it is stored in. Call `orderLine` when the
    /// line is complete.
    pub fn setStored(self: *Buffer, x: u16, y: u16, str: []const u8, max_width: u16, style: Style) u16 {
        var cx = x;
        const end: u16 = @intCast(@min(@as(u32, x) + max_width, self.area.right()));
        var it = text_mod.graphemes(str);
        while (it.next()) |g| {
            // Controls and stray marks take no room, here as in `width`.
            if (g.width == 0) continue;
            // Don't half-write a wide glyph at the clip boundary.
            if (cx +| g.width > end) break;
            if (self.area.contains(.{ .x = cx, .y = y })) {
                cx += self.put(cx, y, g.bytes, g.width, style);
            } else cx += g.width;
        }
        return cx;
    }

    /// Puts the cells of one line of text in the order in which they are read,
    /// if any of it runs from right to left. Styles and links move along.
    /// Without a direction the first letter sets it.
    pub fn orderLine(self: *Buffer, x: u16, y: u16, width: u16, direction: ?bidi.Direction) void {
        const row = self.area.intersection(.init(x, y, width, 1));
        if (row.isEmpty() or row.width > bidi.max_units) return;
        const cells = self.cells[self.indexOf(row.x, row.y)..][0..row.width];
        for (cells) |*cell| {
            if (cell.symbol[0] >= 0xd6 and bidi.isRtl(cell.codepoint())) break;
        } else if (direction != .rtl) return;

        var line: bidi.Line = .{};
        var starts: [bidi.max_units]u16 = undefined;
        for (cells, 0..) |*cell, i| {
            if (cell.width == 0) continue;
            starts[line.len] = @intCast(i);
            _ = line.append(cell.codepoint());
        }
        line.resolve(direction);
        var stored: [bidi.max_units]Cell = undefined;
        @memcpy(stored[0..cells.len], cells);
        var at: usize = 0;
        for (line.order[0..line.len]) |i| {
            const cell = &stored[starts[i]];
            cells[at] = cell.*;
            if (line.levels[i] % 2 == 1) if (bidi.mirrored(line.cps[i])) |other| {
                var bytes: [4]u8 = undefined;
                if (std.unicode.utf8Encode(other, &bytes)) |n| cells[at].setSymbol(bytes[0..n]) else |_| {}
            };
            if (cell.width == 2) cells[at + 1] = stored[starts[i] + 1];
            at += @max(cell.width, 1);
        }
    }

    /// Before a cell is overwritten, blanks the other half of a wide glyph
    /// that covers it, so half a glyph never stays behind.
    fn splitWide(self: *Buffer, x: u16, y: u16) void {
        const cell = self.getCell(x, y);
        if (cell.width == 0 and x > self.area.x) {
            const left = self.getCell(x - 1, y);
            if (left.width == 2) left.* = .{ .style = left.style };
        } else if (cell.width == 2 and x + 1 < self.area.right()) {
            const tail = self.getCell(x + 1, y);
            if (tail.width == 0) tail.* = .{ .style = tail.style };
        }
    }

    /// Applies a style to every cell in `area` without touching symbols.
    pub fn setStyle(self: *Buffer, area: Rect, style: Style) void {
        const clipped = self.area.intersection(area);
        var y = clipped.y;
        while (y < clipped.bottom()) : (y += 1) {
            var x = clipped.x;
            while (x < clipped.right()) : (x += 1) {
                self.getCell(x, y).style = style;
            }
        }
    }

    /// Puts `style` over what is drawn in `area`, see `Style.over`.
    pub fn restyle(self: *Buffer, area: Rect, style: Style) void {
        const clipped = self.area.intersection(area);
        var y = clipped.y;
        while (y < clipped.bottom()) : (y += 1) {
            for (0..clipped.width) |i| {
                const cell = self.getCell(clipped.x + @as(u16, @intCast(i)), y);
                cell.style = style.over(cell.style);
            }
        }
    }

    /// Fills `area` with a symbol and style.
    pub fn fill(self: *Buffer, area: Rect, symbol: []const u8, style: Style) void {
        const clipped = self.area.intersection(area);
        var y = clipped.y;
        while (y < clipped.bottom()) : (y += 1) {
            var x = clipped.x;
            while (x < clipped.right()) {
                x += self.setCell(x, y, symbol, style);
            }
        }
    }

    pub const Change = struct { x: u16, y: u16, cell: *const Cell };

    /// Calls `emit` for every cell that differs between `self` (the new
    /// frame) and `previous`. Both buffers must have the same area.
    pub fn diff(self: *const Buffer, previous: *const Buffer, context: anytype, comptime emit: fn (@TypeOf(context), Change) anyerror!void) !void {
        std.debug.assert(std.meta.eql(self.area, previous.area));
        for (self.cells, previous.cells, 0..) |*new_cell, *old_cell, i| {
            if (!new_cell.same(old_cell)) {
                const x: u16 = self.area.x + @as(u16, @intCast(i % self.area.width));
                const y: u16 = self.area.y + @as(u16, @intCast(i / self.area.width));
                try emit(context, .{ .x = x, .y = y, .cell = &self.cells[i] });
            }
        }
    }
};

test "buffer set and get" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    _ = buf.setString(1, 1, "héllo", 10, Style.default.withBold());
    try std.testing.expectEqualStrings("h", buf.getCell(1, 1).bytes());
    try std.testing.expectEqualStrings("é", buf.getCell(2, 1).bytes());
    try std.testing.expect(buf.getCell(2, 1).style.mods.bold);
}

test "setString clips at max width and bounds" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 5, 1));
    defer buf.deinit();

    const end = buf.setString(0, 0, "abcdefgh", 3, .{});
    try std.testing.expectEqual(@as(u16, 3), end);
    try std.testing.expectEqualStrings(" ", buf.getCell(3, 0).bytes());
    // Out-of-bounds writes are ignored.
    _ = buf.setCell(99, 0, "x", .{});
}

test "wide glyphs occupy two cells" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 6, 1));
    defer buf.deinit();

    const end = buf.setString(0, 0, "世界", 6, .{});
    try std.testing.expectEqual(@as(u16, 4), end);
    try std.testing.expectEqualStrings("世", buf.getCell(0, 0).bytes());
    try std.testing.expectEqual(@as(u2, 2), buf.getCell(0, 0).width);
    // The second column is a placeholder that renders nothing.
    try std.testing.expectEqual(@as(u2, 0), buf.getCell(1, 0).width);
    try std.testing.expectEqualStrings("界", buf.getCell(2, 0).bytes());
}

test "wide glyph is not torn at the clip boundary" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();

    // Only 1 column left after "abc", so the wide glyph is dropped.
    const end = buf.setString(0, 0, "abc世", 4, .{});
    try std.testing.expectEqual(@as(u16, 3), end);
    try std.testing.expectEqualStrings(" ", buf.getCell(3, 0).bytes());
}

test "diff reports only changed cells" {
    var old = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 2));
    defer old.deinit();
    var new = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 2));
    defer new.deinit();

    _ = new.setCell(2, 1, "x", .{});

    const Counter = struct {
        changes: std.ArrayList(Buffer.Change),
        alloc: std.mem.Allocator,
        fn emit(self: *@This(), change: Buffer.Change) anyerror!void {
            try self.changes.append(self.alloc, change);
        }
    };
    var counter: Counter = .{ .changes = .empty, .alloc = std.testing.allocator };
    defer counter.changes.deinit(std.testing.allocator);

    try new.diff(&old, &counter, Counter.emit);
    try std.testing.expectEqual(@as(usize, 1), counter.changes.items.len);
    try std.testing.expectEqual(@as(u16, 2), counter.changes.items[0].x);
    try std.testing.expectEqual(@as(u16, 1), counter.changes.items[0].y);
}

test "a cluster shares one cell" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 8, 1));
    defer buf.deinit();
    const end = buf.setString(0, 0, "👨‍👩‍👧‍👦e\u{301}\u{200b}x", 8, .{});
    try std.testing.expectEqual(4, end);
    try std.testing.expectEqualStrings("👨‍👩‍👧‍👦", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("e\u{301}", buf.getCell(2, 0).bytes());
    try std.testing.expectEqualStrings("x", buf.getCell(3, 0).bytes());
    // Too long for a cell: cut between codepoints.
    _ = buf.setCell(0, 0, "a" ++ "\u{301}" ** 20, .{});
    try std.testing.expect(std.unicode.utf8ValidateSlice(buf.getCell(0, 0).bytes()));
}

test "overwriting half a wide glyph blanks the other half" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();
    _ = buf.setString(0, 0, "世界", 4, .{});
    _ = buf.setCell(1, 0, "x", .{});
    try std.testing.expectEqualStrings(" ", buf.getCell(0, 0).bytes());
    _ = buf.setCell(2, 0, "y", .{});
    try std.testing.expectEqual(1, buf.getCell(3, 0).width);
}

test "invalid bytes are replaced" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();
    _ = buf.setString(0, 0, "a\x9bb", 4, .{});
    try std.testing.expectEqualStrings("\u{fffd}", buf.getCell(1, 0).bytes());
}

test "right-to-left text keeps its styles and wide characters" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();
    const bold = Style.default.withBold();
    var x = buf.setStored(0, 0, "a \u{5d0}", 10, .{});
    x = buf.setStored(x, 0, "\u{5d1}(", 10, bold);
    x = buf.setStored(x, 0, "世\u{5d2}", 10, .{});
    buf.orderLine(0, 0, x, null);
    // The wide character has a direction of its own, and splits the rest.
    for ([_][]const u8{ "a", " ", "\u{5d1}", "\u{5d0}", "(", "世", "", "\u{5d2}" }, 0..) |expected, i|
        try std.testing.expectEqualStrings(expected, buf.getCell(@intCast(i), 0).bytes());
    try std.testing.expect(buf.getCell(2, 0).style.mods.bold and !buf.getCell(3, 0).style.mods.bold);
    buf.reset();
    try std.testing.expectEqual(4, buf.setString(1, 0, "\u{5d0}(\u{5d1}", 9, .{}));
    for ([_][]const u8{ " ", "\u{5d1}", ")", "\u{5d0}" }, 0..) |expected, i|
        try std.testing.expectEqualStrings(expected, buf.getCell(@intCast(i), 0).bytes());
}
