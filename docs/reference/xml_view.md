# XmlView

`XmlView`: collapsible XML and HTML element tree with inline attributes,
text content, and an element path bar.

![XmlView](../screenshots/xml_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawXmlView(s: *Stage) !void {
    const folded = try s.once([_]bool{false} ** 5);
    try s.widget(zui.XmlView{
        .selected = 2,
        .folded = folded,
        .nodes = &.{
            .{ .tag = "menu", .attrs = "season=\"autumn\"", .depth = 0 },
            .{ .tag = "course", .attrs = "name=\"ramen\"", .depth = 1 },
            .{ .tag = "dish", .attrs = "id=\"shoyu\" price=\"16\"", .text = "Shoyu Ramen", .depth = 2 },
            .{ .tag = "dish", .attrs = "id=\"miso\" price=\"17\"", .text = "Miso Ramen", .depth = 2 },
            .{ .tag = "pairing", .attrs = "pour=\"junmai\"", .depth = 1 },
        },
    });
}
```

## Reference

From [`src/widget/xml_view.zig`](../../src/widget/xml_view.zig).

```zig
pub const XmlView = struct {
    nodes: []const XmlNode = &.{},
    /// Optional caller-owned fold flags indexed by node index.
    folded: []bool = &.{},
    show_path: bool = true,
    show_attrs: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No XML elements",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    attr_warning_style: Style = Style.default.withFg(.yellow),
    text_success_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Node index chosen with Enter or double-click, once.
    pub fn takePicked(self: *XmlView) ?usize;

    /// Up/Down navigates elements; Left/Right/Space folds; Enter picks.
    pub fn handleKey(self: *XmlView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *XmlView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: XmlView, area: Rect, buf: *Buffer) void;
};

pub const XmlNode = struct {
    tag: []const u8,
    attrs: []const u8 = "",
    text: []const u8 = "",
    depth: u8 = 0,
};
```
