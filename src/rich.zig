//! Styled text: `Span`s make up a `Line`, and `Line`s a `Text`.
//!
//! ```zig
//! const line: zui.Line = .{ .spans = &.{
//!     .{ .text = "error", .style = zui.Style.default.withFg(.red) },
//!     .{ .text = ": file not found" },
//! } };
//! ```
//!
//! Nothing here allocates. A wrapped or cut line is a `Slice`, a view into
//! the spans it came from.

const std = @import("std");
const bidi = @import("bidi.zig");
const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const style_mod = @import("style.zig");
const text_mod = @import("text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// A run of text in one style.
pub const Span = struct {
    text: []const u8,
    /// Drawn over the style of the widget, see `Style.over`.
    style: Style = .{},
};

pub const Alignment = enum { left, center, right };

pub const Line = struct {
    spans: []const Span,
    /// Replaces the alignment of the widget it is drawn in.
    alignment: ?Alignment = null,

    pub fn all(self: Line) Slice {
        return .{ .spans = self.spans, .end = .{ .span = self.spans.len } };
    }

    pub fn width(self: Line) u16 {
        return self.all().width();
    }

    /// The start of the line, as far as it fits in `max_width` columns.
    pub fn truncate(self: Line, max_width: u16) Slice {
        return self.all().truncate(max_width);
    }

    /// Draws from (x, y), clipped to `max_width` columns. Returns the x
    /// position after the last written cell.
    pub fn draw(self: Line, buf: *Buffer, x: u16, y: u16, max_width: u16, base: Style) u16 {
        return self.all().draw(buf, x, y, max_width, base);
    }

    /// Wraps like `text.wrap`. A word may run across several spans.
    pub fn wrap(self: Line, max_width: u16, options: text_mod.WrapOptions) WrapIterator {
        return .{
            .spans = self.spans,
            .max_width = @max(max_width, 1),
            .options = options,
            .at = (Position{}).normalized(self.spans),
        };
    }
};

pub const Text = struct {
    lines: []const Line,

    pub fn width(self: Text) u16 {
        var widest: u16 = 0;
        for (self.lines) |line| widest = @max(widest, line.width());
        return widest;
    }

    /// Rows needed at this width.
    pub fn height(self: Text, max_width: u16, wrap: bool) usize {
        if (!wrap) return self.lines.len;
        var n: usize = 0;
        for (self.lines) |line| {
            var it = line.wrap(max_width, .{});
            var rows: usize = 0;
            while (it.next()) |_| rows += 1;
            n += @max(rows, 1);
        }
        return n;
    }
};

/// Text for one cell or item: plain in the widget's style, or styled.
pub const Content = union(enum) {
    text: []const u8,
    line: Line,

    /// As spans. `storage` holds the one that plain text needs.
    pub fn toLine(self: Content, storage: *[1]Span) Line {
        return switch (self) {
            .line => |line| line,
            .text => |text| blk: {
                storage[0] = .{ .text = text };
                break :blk .{ .spans = storage };
            },
        };
    }

    pub fn width(self: Content) u16 {
        return switch (self) {
            .text => |text| text_mod.width(text),
            .line => |line| line.width(),
        };
    }

    /// Draws one row in `area`. What does not fit is cut, and `ellipsis`
    /// shows that.
    pub fn draw(self: Content, area: Rect, buf: *Buffer, base: Style, alignment: Alignment, ellipsis: []const u8) void {
        if (area.isEmpty()) return;
        var storage: [1]Span = undefined;
        const line = self.toLine(&storage);
        const full = line.width();
        const mark = if (full > area.width) text_mod.width(ellipsis) else 0;
        const cut = mark > 0 and mark < area.width;
        const shown = line.truncate(if (cut) area.width - mark else area.width);
        const x = alignedX(line.alignment orelse alignment, area, @min(full, area.width));
        _ = shown.drawWith(buf, x, area.y, area.right() - x, base, if (cut) ellipsis else "");
    }

    /// Rows needed at this width when wrapped. At least one.
    pub fn wrappedHeight(self: Content, max_width: u16) u16 {
        var storage: [1]Span = undefined;
        var it = self.toLine(&storage).wrap(max_width, .{});
        var n: u16 = 0;
        while (it.next()) |_| n +|= 1;
        return @max(n, 1);
    }

    pub fn drawWrapped(self: Content, area: Rect, buf: *Buffer, base: Style, alignment: Alignment) void {
        if (area.isEmpty()) return;
        var storage: [1]Span = undefined;
        const line = self.toLine(&storage);
        var it = line.wrap(area.width, .{});
        var y = area.y;
        while (it.next()) |part| : (y += 1) {
            if (y >= area.bottom()) return;
            const x = alignedX(line.alignment orelse alignment, area, part.width());
            _ = part.drawWith(buf, x, y, area.right() - x, base, if (it.hyphen) "-" else "");
        }
    }
};

/// Where text of this width starts in `area`.
pub fn alignedX(alignment: Alignment, area: Rect, width: u16) u16 {
    const free = area.width -| width;
    return area.x + switch (alignment) {
        .left => 0,
        .center => free / 2,
        .right => free,
    };
}

/// A place in a list of spans.
pub const Position = struct {
    span: usize = 0,
    byte: usize = 0,

    /// The end of one span is the start of the next.
    fn normalized(self: Position, spans: []const Span) Position {
        var p = self;
        while (p.span < spans.len and p.byte >= spans[p.span].text.len) p = .{ .span = p.span + 1 };
        return p;
    }
};

/// Part of a line, from `start` up to `end`.
pub const Slice = struct {
    spans: []const Span,
    start: Position = .{},
    end: Position,

    /// Steps through the pieces of spans it covers.
    pub fn iterator(self: Slice) Iterator {
        return .{ .slice = self, .span = self.start.span };
    }

    pub const Iterator = struct {
        slice: Slice,
        span: usize,

        pub fn next(self: *Iterator) ?Span {
            const s = self.slice;
            while (self.span < s.spans.len and self.span <= s.end.span) {
                const i = self.span;
                self.span += 1;
                const whole = s.spans[i];
                const from = if (i == s.start.span) s.start.byte else 0;
                const to = if (i == s.end.span) s.end.byte else whole.text.len;
                if (from < to) return .{ .text = whole.text[from..to], .style = whole.style };
            }
            return null;
        }
    };

    pub fn width(self: Slice) u16 {
        var total: u16 = 0;
        var it = self.iterator();
        while (it.next()) |span| total +|= text_mod.width(span.text);
        return total;
    }

    /// What is left after `columns` columns. `pad` is 1 when that cuts a wide
    /// character in half.
    pub fn skip(self: Slice, columns: u16) struct { rest: Slice, pad: u16 } {
        var left = columns;
        var i = self.start.span;
        while (i < self.spans.len and i <= self.end.span) : (i += 1) {
            const from = if (i == self.start.span) self.start.byte else 0;
            const to = if (i == self.end.span) self.end.byte else self.spans[i].text.len;
            var it = text_mod.graphemes(self.spans[i].text[from..to]);
            while (it.next()) |g| {
                if (left > 0 and g.width <= left) {
                    left -= g.width;
                    continue;
                }
                // A mark without width stays with what it marks.
                const byte = from + g.offset + if (left > 0) g.bytes.len else 0;
                return .{ .rest = .{ .spans = self.spans, .start = .{ .span = i, .byte = byte }, .end = self.end }, .pad = left };
            }
        }
        return .{ .rest = .{ .spans = self.spans, .start = self.end, .end = self.end }, .pad = 0 };
    }

    pub fn truncate(self: Slice, max_width: u16) Slice {
        var left = max_width;
        var i = self.start.span;
        while (i < self.spans.len and i <= self.end.span) : (i += 1) {
            const from = if (i == self.start.span) self.start.byte else 0;
            const to = if (i == self.end.span) self.end.byte else self.spans[i].text.len;
            const piece = self.spans[i].text[from..to];
            const fits = text_mod.truncate(piece, left);
            if (fits.len < piece.len)
                return .{ .spans = self.spans, .start = self.start, .end = .{ .span = i, .byte = from + fits.len } };
            left -= text_mod.width(fits);
        }
        return self;
    }

    /// The direction of the paragraph it is part of, or null without letters.
    pub fn direction(self: Slice) ?bidi.Direction {
        if (self.spans.len == 0) return null;
        // Back to the line break before it.
        var at: Position = .{};
        var i = @min(self.start.span, self.spans.len - 1);
        while (true) : (i -= 1) {
            const before = self.spans[i].text[0..if (i == self.start.span) self.start.byte else self.spans[i].text.len];
            if (std.mem.lastIndexOfScalar(u8, before, '\n')) |nl| {
                at = .{ .span = i, .byte = nl + 1 };
                break;
            }
            if (i == 0) break;
        }
        for (self.spans[at.span..], at.span..) |span, k| {
            const rest = span.text[if (k == at.span) at.byte else 0..];
            const end = std.mem.indexOfScalar(u8, rest, '\n');
            if (bidi.directionOf(rest[0 .. end orelse rest.len])) |found| return found;
            if (end != null) return null;
        }
        return null;
    }

    pub fn draw(self: Slice, buf: *Buffer, x: u16, y: u16, max_width: u16, base: Style) u16 {
        return self.drawWith(buf, x, y, max_width, base, "");
    }

    /// Draws it with a sign after the last character, such as a hyphen.
    pub fn drawWith(self: Slice, buf: *Buffer, x: u16, y: u16, max_width: u16, base: Style, sign: []const u8) u16 {
        const end = x +| max_width;
        var cx = x;
        var it = self.iterator();
        while (it.next()) |span| {
            const fits = text_mod.truncate(span.text, end - cx);
            cx = buf.setStored(cx, y, fits, end - cx, span.style.over(base));
            if (fits.len < span.text.len) break;
        }
        cx = buf.setStored(cx, y, sign, end - cx, base);
        buf.orderLine(x, y, cx - x, self.direction());
        return cx;
    }
};

pub const WrapIterator = struct {
    spans: []const Span,
    max_width: u16,
    options: text_mod.WrapOptions = .{},
    at: Position = .{},
    /// See `text.WrapIterator.hyphen`.
    hyphen: bool = false,

    pub fn next(self: *WrapIterator) ?Slice {
        self.hyphen = false;
        if (self.at.span >= self.spans.len) return null;
        const start = self.at;
        const found = text_mod.findBreak(Source{ .spans = self.spans, .at = start }, self.max_width, self.options);
        self.at = found.next;
        self.hyphen = found.hyphen;
        return .{ .spans = self.spans, .start = start, .end = found.end };
    }
};

const Source = struct {
    spans: []const Span,
    at: Position,

    pub const Pos = Position;

    pub fn next(self: *Source) ?text_mod.Token(Position) {
        const at = self.at.normalized(self.spans);
        if (at.span >= self.spans.len) return null;
        var it: text_mod.GraphemeIterator = .{ .text = self.spans[at.span].text, .i = at.byte };
        const g = it.next().?;
        self.at = (Position{ .span = at.span, .byte = it.i }).normalized(self.spans);
        return .{ .cp = g.cp, .width = g.width, .newline = g.isNewline(), .at = at, .after = self.at };
    }
};

const testing = std.testing;
const red = Style.default.withFg(.red);

fn expectLines(expected: []const []const u8, line: Line, max_width: u16) !void {
    var it = line.wrap(max_width, .{});
    for (expected) |want| {
        const got = it.next() orelse return error.TooFewLines;
        var joined: [64]u8 = undefined;
        var len: usize = 0;
        var pieces = got.iterator();
        while (pieces.next()) |span| {
            @memcpy(joined[len..][0..span.text.len], span.text);
            len += span.text.len;
        }
        try testing.expectEqualStrings(want, joined[0..len]);
    }
    try testing.expectEqual(null, it.next());
}

test "a word split over spans wraps as one word" {
    const line: Line = .{ .spans = &.{ .{ .text = "see foo" }, .{ .text = "bar", .style = red }, .{ .text = "" }, .{ .text = " end" } } };
    try testing.expectEqual(14, line.width());
    try expectLines(&.{ "see", "foobar", "end" }, line, 7);
    try expectLines(&.{"see foobar end"}, line, 20);
    try expectLines(&.{}, .{ .spans = &.{.{ .text = "" }} }, 5);
}

test "wrapping spans agrees with wrapping plain text" {
    const content = "The quick-brown 世界。fox  jumps\nover ex\u{ad}tra lines";
    var w: u16 = 1;
    while (w < 30) : (w += 1) {
        var plain = text_mod.wrap(content, w);
        var rich = (Line{ .spans = &.{ .{ .text = content[0..7] }, .{ .text = content[7..12] }, .{ .text = content[12..] } } }).wrap(w, .{});
        while (plain.next()) |want| {
            const got = rich.next().?;
            try testing.expectEqual(text_mod.width(want), got.width());
            try testing.expectEqual(plain.hyphen, rich.hyphen);
        }
        try testing.expectEqual(null, rich.next());
    }
}

test "drawing keeps each style and stops at the width" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 8, 1));
    defer buf.deinit();
    const line: Line = .{ .spans = &.{ .{ .text = "ab" }, .{ .text = "世c", .style = red }, .{ .text = "d" } } };
    const base = Style.default.withFg(.blue).withBold();
    try testing.expectEqual(2, line.draw(&buf, 0, 0, 3, base));
    try testing.expectEqualStrings(" ", buf.getCell(2, 0).bytes());
    try testing.expectEqual(6, line.draw(&buf, 0, 0, 8, base));
    try testing.expectEqual(base, buf.getCell(0, 0).style);
    try testing.expectEqual(red.withBold(), buf.getCell(4, 0).style);
    try testing.expectEqual(2, line.truncate(3).width());
    try testing.expectEqual(6, line.truncate(99).width());
}

test "text height counts wrapped rows and blank lines" {
    const doc: Text = .{ .lines = &.{ .{ .spans = &.{.{ .text = "one two" }} }, .{ .spans = &.{} } } };
    try testing.expectEqual(3, doc.height(4, true));
    try testing.expectEqual(2, doc.height(4, false));
    try testing.expectEqual(7, doc.width());
}

test "content is cut with an ellipsis" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 6, 2));
    defer buf.deinit();
    (Content{ .text = "abcdefgh" }).draw(.init(0, 0, 6, 1), &buf, .{}, .left, "…");
    (Content{ .line = .{ .spans = &.{.{ .text = "ab" }}, .alignment = .right } }).draw(.init(0, 1, 6, 1), &buf, .{}, .left, "…");
    try testing.expectEqualStrings("…", buf.getCell(5, 0).bytes());
    try testing.expectEqualStrings("e", buf.getCell(4, 0).bytes());
    try testing.expectEqualStrings("b", buf.getCell(5, 1).bytes());
    try testing.expectEqual(2, (Content{ .text = "ab cd" }).wrappedHeight(3));
    try testing.expectEqual(1, (Content{ .text = "" }).wrappedHeight(3));
}

test "skipping columns of a line" {
    const line: Line = .{ .spans = &.{ .{ .text = "ab" }, .{ .text = "世c" } } };
    try testing.expectEqual(3, line.all().skip(2).rest.width());
    const cut = line.all().skip(3);
    try testing.expectEqual(1, cut.rest.width());
    try testing.expectEqual(1, cut.pad);
    try testing.expectEqual(0, line.all().skip(9).rest.width());
    try testing.expectEqual(5, line.all().skip(0).rest.width());
}

test "a right-to-left paragraph keeps its direction on every row" {
    // Three Hebrew letters, then English that wraps to a row of its own.
    const line: Line = .{ .spans = &.{ .{ .text = "one\n\u{5d0}\u{5d1}\u{5d2} " }, .{ .text = "ok!", .style = red } } };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 4, 3));
    defer buf.deinit();
    (Content{ .line = line }).drawWrapped(buf.area, &buf, .{}, .left);
    const shown = try @import("testing.zig").dump(testing.allocator, &buf);
    defer testing.allocator.free(shown);
    try testing.expectEqualStrings("one\n\u{5d2}\u{5d1}\u{5d0}\n!ok", shown);
    // The sign for what is cut comes last, which is on the left.
    (Content{ .text = "\u{5d0}\u{5d1}\u{5d2}\u{5d3}\u{5d4}" }).draw(.init(0, 0, 4, 1), &buf, .{}, .left, "…");
    try testing.expectEqualStrings("…", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("\u{5d0}", buf.getCell(3, 0).bytes());
}
