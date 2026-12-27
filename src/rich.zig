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

    pub fn draw(self: Slice, buf: *Buffer, x: u16, y: u16, max_width: u16, base: Style) u16 {
        const end = x +| max_width;
        var cx = x;
        var it = self.iterator();
        while (it.next()) |span| {
            const fits = text_mod.truncate(span.text, end - cx);
            cx = buf.setString(cx, y, fits, end - cx, span.style.over(base));
            if (fits.len < span.text.len) break;
        }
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
