# InspectorPane

`InspectorPane`: tabbed record-detail sidebar switching between structured
properties, raw payload lines, and recent events.

![InspectorPane](../screenshots/inspector_pane.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawInspectorPane(s: *Stage) !void {
    try s.widget(zui.InspectorPane{
        .title = "Order #1084",
        .properties = &.{
            .{ .key = "table", .value = "7 (counter)" },
            .{ .key = "items", .value = "2x Shoyu, 1x Gyoza" },
            .{ .key = "total", .value = "$43.00" },
            .{ .key = "payment", .value = "card ··4821" },
        },
        .payload = "{\n  \"id\": 1084,\n  \"table\": 7,\n  \"paid\": true\n}",
        .events = &.{
            .{ .time = "19:12", .message = "ticket fired to broth" },
            .{ .time = "19:19", .message = "served at counter" },
        },
    });
}
```

## Reference

From [`src/widget/inspector_pane.zig`](../../src/widget/inspector_pane.zig).

```zig
pub const InspectorPane = struct {
    title: []const u8 = "",
    tab: InspectorTab = .properties,
    properties: []const InspectorField = &.{},
    payload: []const u8 = "",
    events: []const InspectorEvent = &.{},
    selected: usize = 0,
    offset: usize = 0,
    empty_text: []const u8 = "Empty",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withFg(.cyan),
    tab_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *InspectorPane, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *InspectorPane, event: MouseEvent, area: Rect) bool;

    pub fn render(self: InspectorPane, area: Rect, buf: *Buffer) void;
};

pub const InspectorTab = enum { properties, payload, events };

pub const InspectorField = struct {
    key: []const u8,
    value: []const u8,
};

pub const InspectorEvent = struct {
    time: []const u8 = "",
    message: []const u8,
    is_error: bool = false,
};
```
