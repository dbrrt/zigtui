# SchemaView

`SchemaView`: nested JSON Schema or API payload field tree with types,
required markers, defaults, and descriptions.

![SchemaView](../screenshots/schema_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSchemaView(s: *Stage) !void {
    try s.widget(zui.SchemaView{
        .title = "OrderTicket",
        .selected = 2,
        .fields = &.{
            .{ .name = "table", .type_name = "u16", .required = true, .description = "Dining table" },
            .{ .name = "items", .type_name = "[]LineItem", .required = true, .description = "Ordered bowls" },
            .{ .name = "sku", .type_name = "string", .depth = 1, .required = true, .description = "Dish code" },
            .{ .name = "qty", .type_name = "u8", .depth = 1, .default_value = "1", .description = "Portions" },
            .{ .name = "spice", .type_name = "enum", .depth = 1, .default_value = "\"mild\"", .description = "Heat level" },
        },
    });
}
```

## Reference

From [`src/widget/schema_view.zig`](../../src/widget/schema_view.zig).

```zig
pub const SchemaView = struct {
    title: []const u8 = "",
    fields: []const SchemaField = &.{},
    show_header: bool = true,
    show_defaults: bool = true,
    show_descriptions: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No schema fields",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withBold(),
    type_accent_style: Style = Style.default.withFg(.cyan),
    required_style: Style = Style.default.withFg(.red).withBold(),
    default_info_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Field index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SchemaView) ?usize;

    pub fn handleKey(self: *SchemaView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SchemaView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SchemaView, area: Rect, buf: *Buffer) void;
};

pub const SchemaField = struct {
    name: []const u8,
    type_name: []const u8,
    depth: u8 = 0,
    required: bool = false,
    default_value: []const u8 = "",
    description: []const u8 = "",
};
```
