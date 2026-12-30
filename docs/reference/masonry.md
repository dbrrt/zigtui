# Masonry

`Masonry`: variable-height cards packed into the shortest column, exposing
both caller-slice `layout` rects and built-in card rendering.

![Masonry](../screenshots/masonry.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMasonry(s: *Stage) !void {
    try s.widget(zui.Masonry{
        .columns = 2,
        .gap = 2,
        .selected = 0,
        .cards = &.{
            .{ .title = "Broth Station", .tag = "3", .body = "pork stock 8h\nshoyu tare\naroma oil" },
            .{ .title = "Grill", .tag = "2", .body = "chashu torch" },
            .{ .title = "Pass", .tag = "4", .body = "table 7 · 2 bowls\ntable 3 · gyoza" },
            .{ .title = "Cold Prep", .tag = "1", .body = "ajitama eggs" },
        },
    });
}
```

## Reference

From [`src/widget/masonry.zig`](../../src/widget/masonry.zig).

```zig
pub const Masonry = struct {
    cards: []const MasonryCard = &.{},
    columns: u8 = 2,
    gap: u16 = 1,
    row_gap: u16 = 0,
    selected: usize = 0,
    scroll: u16 = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No cards",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Card index activated with Enter or double-click, once.
    pub fn takePicked(self: *Masonry) ?usize;

    /// Packs cards into columns inside `area`, writing visible rects into `out`.
    pub fn layout(self: Masonry, area: Rect, out: []Rect) []Rect;

    pub fn handleKey(self: *Masonry, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *Masonry, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Masonry, area: Rect, buf: *Buffer) void;
};

pub const MasonryCard = struct {
    title: []const u8,
    body: []const u8 = "",
    tag: []const u8 = "",
    /// `0` sizes the card to its title row plus body lines.
    height: u16 = 0,
};
```
