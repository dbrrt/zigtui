# Carousel

`Carousel`: paged slides with a title, wrapped or multi-line body, optional
tag, and dot indicators navigated by keyboard or mouse.

![Carousel](../screenshots/carousel.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCarousel(s: *Stage) !void {
    try s.widget(zui.Carousel{
        .selected = 0,
        .slides = &.{
            .{ .title = "Shoyu Ramen", .tag = "chef pick", .body = "18-hour chicken & dashi broth\nhand-cut rye noodles, ajitama" },
            .{ .title = "Yuzu Spritz", .tag = "seasonal", .body = "Fresh Kochi yuzu, soda, shiso\nzero-proof option at the bar" },
            .{ .title = "Matcha Terrine", .tag = "dessert", .body = "Uji ceremonial matcha ganache\ntoasted black sesame cream" },
        },
    });
}
```

## Reference

From [`src/widget/carousel.zig`](../../src/widget/carousel.zig).

```zig
pub const Carousel = struct {
    slides: []const CarouselSlide = &.{},
    selected: usize = 0,
    wrap_around: bool = true,
    show_dots: bool = true,
    show_counter: bool = true,
    empty_text: []const u8 = "No slides",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    dot_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Left/Right pages between slides; Home/End jumps to first or last.
    pub fn handleKey(self: *Carousel, key: Key) bool;

    /// Clicking the left arrow, right arrow, or bottom dots changes slides.
    pub fn handleMouse(self: *Carousel, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Carousel, area: Rect, buf: *Buffer) void;
};

pub const CarouselSlide = struct {
    title: []const u8,
    body: []const u8 = "",
    tag: []const u8 = "",
};
```
