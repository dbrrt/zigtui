# Block

`Block`: a bordered box with titles, padding and a shadow.

![Block](../screenshots/block.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBlock(s: *Stage) !void {
    const block = try s.keep(zui.Block{
        .title = " menu ",
        .titles = &.{.{ .content = .{ .text = " 3 of 13 " }, .edge = .bottom, .alignment = .right }},
        .borders = .rounded,
        .padding = .symmetric(1, 0),
    });
    try s.show(block, s.area);
    _ = try s.on(block.innerArea(s.area), zui.Paragraph{ .content = "Ramen\nPasta\nTacos", .alignment = .left });
}
```

## Reference

From [`src/widget/block.zig`](../../src/widget/block.zig).

```zig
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

    pub fn render(self: Block, area: Rect, buf: *Buffer) void;

    /// The area inside the borders, where content should be rendered.
    pub fn innerArea(self: Block, area: Rect) Rect;
};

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

    pub fn uniform(n: u16) Padding;

    pub fn symmetric(horizontal: u16, vertical: u16) Padding;
};

/// The light line that goes to these sides of a cell: 1 is up, 2 right,
/// 4 down and 8 left, added up. Corners are round.
pub fn lineTo(sides: u4) []const u8;

/// `new` drawn over `old`, as one character that has the lines of both. When
/// they differ in weight, or `old` is not a line, that is `new`.
pub fn joinLines(old: []const u8, new: []const u8) []const u8;
```
