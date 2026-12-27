//! `Block`: a bordered box with titles, padding and a shadow.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Line-drawing character sets for borders.
pub const BorderSet = struct {
    top_left: []const u8,
    top_right: []const u8,
    bottom_left: []const u8,
    bottom_right: []const u8,
    horizontal: []const u8,
    vertical: []const u8,

    pub const plain: BorderSet = .{
        .top_left = "┌",
        .top_right = "┐",
        .bottom_left = "└",
        .bottom_right = "┘",
        .horizontal = "─",
        .vertical = "│",
    };

    pub const rounded: BorderSet = .{
        .top_left = "╭",
        .top_right = "╮",
        .bottom_left = "╰",
        .bottom_right = "╯",
        .horizontal = "─",
        .vertical = "│",
    };

    pub const double: BorderSet = .{
        .top_left = "╔",
        .top_right = "╗",
        .bottom_left = "╚",
        .bottom_right = "╝",
        .horizontal = "═",
        .vertical = "║",
    };

    pub const thick: BorderSet = .{
        .top_left = "┏",
        .top_right = "┓",
        .bottom_left = "┗",
        .bottom_right = "┛",
        .horizontal = "━",
        .vertical = "┃",
    };

    /// No border characters at all; useful to keep a title and padding
    /// without drawing lines.
    pub const none: BorderSet = .{
        .top_left = " ",
        .top_right = " ",
        .bottom_left = " ",
        .bottom_right = " ",
        .horizontal = " ",
        .vertical = " ",
    };
};

pub const Span = rich.Span;

/// Which edges to draw.
pub const Sides = packed struct(u4) {
    top: bool = true,
    bottom: bool = true,
    left: bool = true,
    right: bool = true,

    pub const all: Sides = .{};
    pub const none: Sides = .{ .top = false, .bottom = false, .left = false, .right = false };
};

pub const Title = struct {
    content: rich.Content,
    edge: enum { top, bottom } = .top,
    alignment: rich.Alignment = .left,
};

pub const Padding = struct {
    left: u16 = 0,
    right: u16 = 0,
    top: u16 = 0,
    bottom: u16 = 0,

    pub fn uniform(n: u16) Padding {
        return .{ .left = n, .right = n, .top = n, .bottom = n };
    }

    pub fn symmetric(horizontal: u16, vertical: u16) Padding {
        return .{ .left = horizontal, .right = horizontal, .top = vertical, .bottom = vertical };
    }
};

/// Lines by the sides they reach: 1 up, 2 right, 4 down, 8 left.
const light_lines = [16][]const u8{ "", "│", "─", "└", "│", "│", "┌", "├", "─", "┘", "─", "┴", "┐", "┤", "┬", "┼" };
const thick_lines = [16][]const u8{ "", "┃", "━", "┗", "┃", "┃", "┏", "┣", "━", "┛", "━", "┻", "┓", "┫", "┳", "╋" };
const double_lines = [16][]const u8{ "", "║", "═", "╚", "║", "║", "╔", "╠", "═", "╝", "═", "╩", "╗", "╣", "╦", "╬" };

fn sidesOf(lines: *const [16][]const u8, symbol: []const u8) ?u4 {
    if (lines == &light_lines) {
        const rounded = [_]struct { []const u8, u4 }{ .{ "╰", 3 }, .{ "╭", 6 }, .{ "╯", 9 }, .{ "╮", 12 } };
        for (rounded) |corner| if (std.mem.eql(u8, symbol, corner[0])) return corner[1];
    }
    // From the end, to find a whole line before its halves.
    var i: usize = 16;
    while (i > 1) {
        i -= 1;
        if (std.mem.eql(u8, symbol, lines[i])) return @intCast(i);
    }
    return null;
}

/// The light line that goes to these sides of a cell: 1 is up, 2 right,
/// 4 down and 8 left, added up. Corners are round.
pub fn lineTo(sides: u4) []const u8 {
    return switch (sides) {
        3 => "╰",
        6 => "╭",
        9 => "╯",
        12 => "╮",
        else => light_lines[sides],
    };
}

/// `new` drawn over `old`, as one character that has the lines of both. When
/// they differ in weight, or `old` is not a line, that is `new`.
pub fn joinLines(old: []const u8, new: []const u8) []const u8 {
    for ([_]*const [16][]const u8{ &light_lines, &thick_lines, &double_lines }) |lines| {
        const a = sidesOf(lines, old) orelse continue;
        const b = sidesOf(lines, new) orelse continue;
        return if (a | b == b) new else lines[a | b];
    }
    return new;
}

/// A bordered box, usually wrapping other widgets: render the block,
/// then render content into `block.innerArea(area)`.
pub const Block = struct {
    title: []const u8 = "",
    /// A title in several styles. Drawn instead of `title` when set.
    title_spans: []const Span = &.{},
    borders: BorderSet = .plain,
    sides: Sides = .all,
    style: Style = .{},
    title_style: Style = .{},
    title_alignment: enum { left, center, right } = .left,
    /// More titles, on the top or bottom edge.
    titles: []const Title = &.{},
    /// Blank cells between the border and the content.
    padding: Padding = .{},
    /// Connect to borders already drawn where this one crosses them. Let
    /// the areas share an edge, see `SplitOptions.overlap`.
    join: bool = false,
    /// Darken what is right of and below the box. Leave a cell free there.
    shadow: bool = false,
    shadow_style: Style = .{ .fg = .bright_black, .bg = .black },

    pub fn render(self: Block, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        if (self.shadow) self.renderShadow(area, buf);

        const left = area.x;
        const top = area.y;
        const right = area.right() - 1;
        const bottom = area.bottom() - 1;
        const b = self.borders;

        if (self.sides.top) self.renderEdge(area, top, b.top_left, b.top_right, buf);
        if (self.sides.bottom and (bottom != top or !self.sides.top)) self.renderEdge(area, bottom, b.bottom_left, b.bottom_right, buf);
        var y = top + @intFromBool(self.sides.top);
        const end = bottom + 1 - @intFromBool(self.sides.bottom);
        while (y < end) : (y += 1) {
            if (self.sides.left) self.put(buf, left, y, b.vertical);
            if (self.sides.right and right != left) self.put(buf, right, y, b.vertical);
        }

        self.renderTitle(area, buf);
        if (area.width <= 2) return;
        for (self.titles) |title| {
            const row = if (title.edge == .top) top else bottom;
            title.content.draw(.init(left + 1, row, area.width - 2, 1), buf, self.title_style, title.alignment, "…");
        }
    }

    fn renderEdge(self: Block, area: Rect, y: u16, left: []const u8, right: []const u8, buf: *Buffer) void {
        for (0..area.width) |i| {
            const symbol = if (i == 0 and self.sides.left)
                left
            else if (i + 1 == area.width and self.sides.right)
                right
            else
                self.borders.horizontal;
            self.put(buf, area.x + @as(u16, @intCast(i)), y, symbol);
        }
    }

    fn put(self: Block, buf: *Buffer, x: u16, y: u16, symbol: []const u8) void {
        if (!buf.area.contains(.{ .x = x, .y = y })) return;
        const joined = if (self.join) joinLines(buf.getCell(x, y).bytes(), symbol) else symbol;
        _ = buf.setCell(x, y, joined, self.style);
    }

    /// Darkens one column to the right and one row below.
    fn renderShadow(self: Block, area: Rect, buf: *Buffer) void {
        const strips = [_]Rect{
            .init(area.right(), area.y +| 1, 1, area.height - 1),
            .init(area.x +| 1, area.bottom(), area.width, 1),
        };
        for (strips) |strip| buf.restyle(strip, self.shadow_style);
    }

    fn renderTitle(self: Block, area: Rect, buf: *Buffer) void {
        if (area.width <= 2) return;
        const plain = [_]Span{.{ .text = self.title, .style = self.title_style }};
        const spans: []const Span = if (self.title_spans.len > 0) self.title_spans else &plain;
        const avail = area.width - 2;
        var w: u16 = 0;
        for (spans) |span| w +|= text.width(span.text);
        w = @min(w, avail);
        var x = switch (self.title_alignment) {
            .left => area.x + 1,
            .center => area.x + 1 + (avail -| w) / 2,
            .right => area.x + 1 + (avail -| w),
        };
        const end = area.x + 1 + avail;
        for (spans) |span| x = buf.setString(x, area.y, span.text, end -| x, span.style);
    }

    /// The area inside the borders, where content should be rendered.
    pub fn innerArea(self: Block, area: Rect) Rect {
        var r = area;
        if (self.sides.left and r.width > 0) {
            r.x += 1;
            r.width -= 1;
        }
        if (self.sides.right and r.width > 0) r.width -= 1;
        if (self.sides.top and r.height > 0) {
            r.y += 1;
            r.height -= 1;
        }
        if (self.sides.bottom and r.height > 0) r.height -= 1;
        const p = self.padding;
        const left = @min(p.left, r.width);
        const top = @min(p.top, r.height);
        return .init(r.x + left, r.y + top, r.width - left -| p.right, r.height - top -| p.bottom);
    }
};

test "block renders borders and title" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 4));
    defer buf.deinit();

    const block = Block{ .title = "Hi", .borders = .rounded };
    block.render(buf.area, &buf);

    try std.testing.expectEqualStrings("╭", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("╯", buf.getCell(9, 3).bytes());
    try std.testing.expectEqualStrings("H", buf.getCell(1, 0).bytes());
    try std.testing.expectEqual(Rect.init(1, 1, 8, 2), block.innerArea(buf.area));
}

test "block with only some sides" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 6, 3));
    defer buf.deinit();

    const block = Block{ .sides = .{ .top = true, .bottom = false, .left = false, .right = false } };
    block.render(buf.area, &buf);

    try std.testing.expectEqualStrings("─", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings(" ", buf.getCell(0, 1).bytes());
    // Only the top edge is consumed by the border.
    try std.testing.expectEqual(Rect.init(0, 1, 6, 2), block.innerArea(buf.area));
}

test "centered title" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 11, 3));
    defer buf.deinit();

    const block = Block{ .title = "abc", .title_alignment = .center };
    block.render(buf.area, &buf);
    try std.testing.expectEqualStrings("a", buf.getCell(4, 0).bytes());
}

test "title spans keep their styles and align as one title" {
    const red = Style.default.withFg(.red);
    const block: Block = .{
        .title_spans = &.{ .{ .text = "ab" }, .{ .text = "[3]", .style = red } },
        .title_alignment = .center,
    };
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, 11, 2));
    defer buf.deinit();
    block.render(buf.area, &buf);
    try std.testing.expectEqualStrings("a", buf.getCell(3, 0).bytes());
    try std.testing.expectEqualStrings("[", buf.getCell(5, 0).bytes());
    try std.testing.expect(buf.getCell(5, 0).style.eql(red));
    try std.testing.expectEqualStrings("─", buf.getCell(8, 0).bytes());

    // A title wider than the box stops before the corner.
    var narrow = try Buffer.init(std.testing.allocator, .init(0, 0, 5, 2));
    defer narrow.deinit();
    block.render(narrow.area, &narrow);
    try std.testing.expectEqualStrings("[", narrow.getCell(3, 0).bytes());
    try std.testing.expectEqualStrings("┐", narrow.getCell(4, 0).bytes());
}

const expectRender = @import("../testing.zig").expectRender;

test "blocks that share an edge join" {
    const Pair = struct {
        pub fn render(_: @This(), area: Rect, buf: *Buffer) void {
            const cols = geometry.areas(2, area, .horizontal, .{ .fill, .fill }, .{ .overlap = 1 });
            const rows = geometry.areas(2, cols[1], .vertical, .{ .fill, .fill }, .{ .overlap = 1 });
            const block: Block = .{ .borders = .rounded, .join = true };
            block.render(cols[0], buf);
            block.render(rows[0], buf);
            block.render(rows[1], buf);
        }
    };
    try expectRender(std.testing.allocator, 7, 5, Pair{},
        \\╭──┬──╮
        \\│  │  │
        \\│  ├──┤
        \\│  │  │
        \\╰──┴──╯
    );
}

test "titles on both edges, and padding" {
    const block: Block = .{
        .title = "a",
        .titles = &.{
            .{ .content = .{ .text = "3/9" }, .alignment = .right },
            .{ .content = .{ .text = "bottom" }, .edge = .bottom, .alignment = .center },
        },
        .padding = .symmetric(2, 1),
    };
    try expectRender(std.testing.allocator, 12, 3, block, "┌a──────3/9┐\n│          │\n└──bottom──┘");
    try std.testing.expectEqual(Rect.init(3, 2, 6, 1), block.innerArea(.init(0, 0, 12, 5)));
    try std.testing.expect(block.innerArea(.init(0, 0, 4, 2)).isEmpty());
}

test "a shadow keeps the text under it" {
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, 6, 4));
    defer buf.deinit();
    buf.fill(buf.area, "x", .{});
    (Block{ .shadow = true }).render(.init(0, 0, 4, 3), &buf);
    try std.testing.expectEqualStrings("x", buf.getCell(4, 1).bytes());
    try std.testing.expect(buf.getCell(4, 1).style.fg.eql(.bright_black));
    try std.testing.expect(buf.getCell(4, 0).style.fg.eql(.default));
    try std.testing.expect(buf.getCell(4, 3).style.fg.eql(.bright_black));
    try std.testing.expect(buf.getCell(0, 3).style.fg.eql(.default));
}
