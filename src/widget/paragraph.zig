//! `Paragraph`: multi-line text, plain or styled, with optional word
//! wrapping, alignment and scrolling.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Alignment = rich.Alignment;

pub const Paragraph = struct {
    content: []const u8 = "",
    /// Styled lines, drawn instead of `content` when not empty.
    lines: []const rich.Line = &.{},
    style: Style = .{},
    alignment: Alignment = .left,
    /// Word-wrap long lines instead of clipping them.
    wrap: bool = false,
    /// First visible line, for scrolling.
    scroll: u16 = 0,
    /// Columns scrolled sideways. Has no effect with `wrap`.
    scroll_x: u16 = 0,
    /// Marks a line that was cut.
    ellipsis: []const u8 = "",

    /// Goes through the rows as they will be drawn.
    const Rows = struct {
        paragraph: *const Paragraph,
        width: u16,
        plain: std.mem.SplitIterator(u8, .scalar),
        wrapped: text.WrapIterator,
        line: usize = 0,
        styled: ?rich.WrapIterator = null,
        /// Holds the span for a line of plain text.
        span: [1]rich.Span = undefined,

        const Row = struct { slice: rich.Slice, alignment: Alignment, hyphen: bool = false };

        fn next(self: *Rows) ?Row {
            const p = self.paragraph;
            if (p.lines.len == 0) {
                const line = (if (p.wrap) self.wrapped.next() else self.plain.next()) orelse return null;
                // All of the text, since the paragraph sets the direction.
                self.span[0] = .{ .text = p.content };
                const start = @intFromPtr(line.ptr) - @intFromPtr(p.content.ptr);
                return .{
                    .slice = .{ .spans = &self.span, .start = .{ .byte = start }, .end = .{ .byte = start + line.len } },
                    .alignment = p.alignment,
                    .hyphen = p.wrap and self.wrapped.hyphen,
                };
            }
            if (self.line >= p.lines.len) return null;
            const line = p.lines[self.line];
            var row: Row = .{ .slice = line.all(), .alignment = line.alignment orelse p.alignment };
            if (p.wrap) {
                const first = self.styled == null;
                if (first) self.styled = line.wrap(self.width, .{});
                if (self.styled.?.next()) |slice| {
                    row.slice = slice;
                    row.hyphen = self.styled.?.hyphen;
                    return row;
                }
                self.styled = null;
                // An empty line still takes a row.
                if (!first) {
                    self.line += 1;
                    return self.next();
                }
            }
            self.line += 1;
            return row;
        }
    };

    fn rows(self: *const Paragraph, width: u16) Rows {
        return .{
            .paragraph = self,
            .width = width,
            .plain = std.mem.splitScalar(u8, self.content, '\n'),
            .wrapped = text.wrap(self.content, width),
        };
    }

    pub fn render(self: Paragraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var it = self.rows(area.width);
        for (0..self.scroll) |_| _ = it.next() orelse return;
        var y = area.y;
        while (y < area.bottom()) : (y += 1) {
            const row = it.next() orelse return;
            self.renderRow(row, .init(area.x, y, area.width, 1), buf);
        }
    }

    fn renderRow(self: Paragraph, row: Rows.Row, area: Rect, buf: *Buffer) void {
        const offset = if (self.wrap) 0 else self.scroll_x;
        const skipped = row.slice.skip(offset);
        const w = skipped.rest.width() +| skipped.pad;
        const x = (if (offset > 0) area.x else rich.alignedX(row.alignment, area, w)) + @min(skipped.pad, area.width);
        const room = area.right() - x;
        const mark = text.width(self.ellipsis);
        const cut = w > area.width and mark > 0 and mark < room;
        const shown = if (cut) skipped.rest.truncate(room - mark) else skipped.rest;
        const sign = if (row.hyphen) "-" else if (cut) self.ellipsis else "";
        _ = shown.drawWith(buf, x, area.y, room, self.style, sign);
    }

    /// How many lines this paragraph needs at the given width. Useful
    /// for sizing a scrollbar or deciding a layout constraint.
    pub fn lineCount(self: Paragraph, width: u16) u16 {
        var it = self.rows(width);
        var n: u16 = 0;
        while (it.next()) |_| n +|= 1;
        return n;
    }

    /// The width of the longest line, for scrolling sideways.
    pub fn contentWidth(self: Paragraph) u16 {
        var it = self.rows(std.math.maxInt(u16));
        var widest: u16 = 0;
        while (it.next()) |row| widest = @max(widest, row.slice.width());
        return widest;
    }
};

test "paragraph splits on newlines" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    const p = Paragraph{ .content = "one\ntwo" };
    p.render(buf.area, &buf);
    try std.testing.expectEqualStrings("o", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("t", buf.getCell(0, 1).bytes());
}

test "paragraph wraps at the area width" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    const p = Paragraph{ .content = "the quick brown fox", .wrap = true };
    p.render(buf.area, &buf);

    // "the quick" then "brown fox".
    try std.testing.expectEqualStrings("t", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("b", buf.getCell(0, 1).bytes());
    try std.testing.expectEqual(@as(u16, 2), p.lineCount(10));
}

test "paragraph scroll skips leading lines" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 2));
    defer buf.deinit();

    const p = Paragraph{ .content = "a\nb\nc", .scroll = 1 };
    p.render(buf.area, &buf);
    try std.testing.expectEqualStrings("b", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("c", buf.getCell(0, 1).bytes());
}

test "right alignment accounts for wide characters" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 6, 1));
    defer buf.deinit();

    // "世界" is 4 columns wide, so it starts at column 2 of 6.
    const p = Paragraph{ .content = "世界", .alignment = .right };
    p.render(buf.area, &buf);
    try std.testing.expectEqualStrings("世", buf.getCell(2, 0).bytes());
}

test "a soft hyphen shows only where the line breaks" {
    const expectRender = @import("../testing.zig").expectRender;
    const p: Paragraph = .{ .content = "ter\u{ad}mi\u{ad}nal", .wrap = true };
    try expectRender(std.testing.allocator, 6, 2, p, "termi-\nnal");
    try expectRender(std.testing.allocator, 8, 1, p, "terminal");
}

test "a wide character in one column does not hang" {
    try std.testing.expectEqual(1, (Paragraph{ .content = "世", .wrap = true }).lineCount(1));
}

test "styled lines wrap, align and scroll" {
    const expectRender = @import("../testing.zig").expectRender;
    const red = Style.default.withFg(.red);
    const p: Paragraph = .{
        .lines = &.{
            .{ .spans = &.{ .{ .text = "error", .style = red }, .{ .text = ": not found" } } },
            .{ .spans = &.{} },
            .{ .spans = &.{.{ .text = "end" }}, .alignment = .right },
        },
        .wrap = true,
    };
    try expectRender(std.testing.allocator, 10, 4, p, "error: not\nfound\n\n       end");
    try std.testing.expectEqual(4, p.lineCount(10));
    var scrolled = p;
    scrolled.scroll = 1;
    try expectRender(std.testing.allocator, 10, 1, scrolled, "found");
}

test "long lines scroll sideways and show where they were cut" {
    const expectRender = @import("../testing.zig").expectRender;
    var p: Paragraph = .{ .content = "0123456789\n世界\nab", .ellipsis = "…" };
    try expectRender(std.testing.allocator, 6, 3, p, "01234…\n世界\nab");
    p.scroll_x = 5;
    try expectRender(std.testing.allocator, 6, 1, p, "56789");
    p.scroll_x = 1;
    try expectRender(std.testing.allocator, 6, 3, p, "12345…\n 界\nb");
    try std.testing.expectEqual(10, p.contentWidth());
}
