//! `Block`: a bordered box with an optional title.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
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

/// A run of text in one style.
pub const Span = struct {
    text: []const u8,
    style: Style = .{},
};

/// Which edges to draw.
pub const Sides = packed struct(u4) {
    top: bool = true,
    bottom: bool = true,
    left: bool = true,
    right: bool = true,

    pub const all: Sides = .{};
    pub const none: Sides = .{ .top = false, .bottom = false, .left = false, .right = false };
};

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

    pub fn render(self: Block, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        const left = area.x;
        const top = area.y;
        const right = area.right() - 1;
        const bottom = area.bottom() - 1;

        if (self.sides.top) {
            var x = left;
            while (x <= right) : (x += 1) _ = buf.setCell(x, top, self.borders.horizontal, self.style);
        }
        if (self.sides.bottom and bottom != top) {
            var x = left;
            while (x <= right) : (x += 1) _ = buf.setCell(x, bottom, self.borders.horizontal, self.style);
        }
        if (self.sides.left) {
            var y = top;
            while (y <= bottom) : (y += 1) _ = buf.setCell(left, y, self.borders.vertical, self.style);
        }
        if (self.sides.right and right != left) {
            var y = top;
            while (y <= bottom) : (y += 1) _ = buf.setCell(right, y, self.borders.vertical, self.style);
        }

        // Corners go last so they overwrite the edge characters.
        if (self.sides.top and self.sides.left)
            _ = buf.setCell(left, top, self.borders.top_left, self.style);
        if (self.sides.top and self.sides.right)
            _ = buf.setCell(right, top, self.borders.top_right, self.style);
        if (self.sides.bottom and self.sides.left)
            _ = buf.setCell(left, bottom, self.borders.bottom_left, self.style);
        if (self.sides.bottom and self.sides.right)
            _ = buf.setCell(right, bottom, self.borders.bottom_right, self.style);

        self.renderTitle(area, buf);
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
        return r;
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
