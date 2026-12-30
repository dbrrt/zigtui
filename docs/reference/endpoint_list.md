# EndpointList

`EndpointList`: what an API offers, in groups that fold, with the method,
the path and its parameters.

![EndpointList](../screenshots/endpoint_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEndpointList(s: *Stage) !void {
    const folded = try s.once([_]bool{ false, false, true });
    try s.widget(zui.net.EndpointList{
        .folded = folded,
        .selected = 2,
        .groups = &.{
            .{ .name = "orders", .items = &.{
                .{ .path = "/orders", .summary = "All open orders" },
                .{ .method = "POST", .path = "/orders", .summary = "Place one", .locked = true },
                .{ .path = "/orders/{id}", .summary = "One order" },
                .{ .method = "DELETE", .path = "/orders/{id}", .summary = "Cancel it", .locked = true },
            } },
            .{ .name = "menu", .items = &.{
                .{ .path = "/menu/{day}", .summary = "Dishes of a day" },
                .{ .path = "/menu.xml", .summary = "For the old till", .deprecated = true },
            } },
            .{ .name = "staff", .items = &.{ .{ .path = "/staff" }, .{ .path = "/staff/{id}" } } },
        },
    });
}
```

## Reference

From [`src/widget/endpoint_list.zig`](../../src/widget/endpoint_list.zig).

```zig
pub const EndpointList = struct {
    groups: []const EndpointGroup = &.{},
    folded: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?Picked = null,
    focused: bool = true,
    style: Style = .{},
    group_style: Style = Style.default.withBold(),
    parameter_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Picked = struct { group: usize, item: usize };

    pub fn takePicked(self: *EndpointList) ?Picked;

    /// Enter opens an endpoint or folds a group, as the left and right keys do.
    pub fn handleKey(self: *EndpointList, key: Key, area: Rect) bool;

    /// A click selects or folds, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *EndpointList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EndpointList, area: Rect, buf: *Buffer) void;
};

pub const Endpoint = struct {
    method: []const u8 = "GET",
    /// Parts in braces are parameters.
    path: []const u8,
    summary: []const u8 = "",
    /// It needs a login.
    locked: bool = false,
    deprecated: bool = false,
};

pub const EndpointGroup = struct {
    name: []const u8,
    items: []const Endpoint = &.{},
};
```
