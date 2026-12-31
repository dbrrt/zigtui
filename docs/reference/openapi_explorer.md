# OpenapiExplorer

`OpenapiExplorer`: OpenAPI 3.1 path-and-operation browser showing HTTP verb,
route template, parameter schema summary, OAuth scope, and try-it trigger.

![OpenapiExplorer](../screenshots/openapi_explorer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOpenapiExplorer(s: *Stage) !void {
    try s.widget(zui.net.OpenapiExplorer{
        .spec_title = "OpenAPI 3.1: Bistro POS v2.4",
        .endpoints = &.{
            .{ .verb = .get, .route_path = "/v2/menus/{date}", .params_summary = "date", .auth_scope = "menu:r" },
            .{ .verb = .post, .route_path = "/v2/orders", .params_summary = "table,items", .auth_scope = "pos:w" },
            .{ .verb = .delete, .route_path = "/v1/tabs/{id}", .params_summary = "id", .auth_scope = "pos:void", .deprecated = true },
        },
    });
}
```

## Reference

From [`src/widget/openapi_explorer.zig`](../../src/widget/openapi_explorer.zig).

```zig
pub const OpenapiExplorer = struct {
    spec_title: []const u8 = "OpenAPI 3.1: Bistro POS v2.4",
    endpoints: []const OpenapiEndpointRow = &.{},
    selected: usize = 0,
    try_requested: ?usize = null,
    show_scopes: bool = true,
    show_params: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No OpenAPI operations loaded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    get_info_style: Style = Style.default.withFg(.cyan).withBold(),
    post_success_style: Style = Style.default.withFg(.green).withBold(),
    patch_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    delete_danger_style: Style = Style.default.withFg(.red).withBold(),
    scope_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verbTag(v: HttpVerbKind) []const u8;

    pub fn deprecatedCount(self: OpenapiExplorer) usize;

    pub fn takeTryRequest(self: *OpenapiExplorer) ?usize;

    pub fn handleKey(self: *OpenapiExplorer, key: Key) bool;

    pub fn handleMouse(self: *OpenapiExplorer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: OpenapiExplorer, area: Rect, buf: *Buffer) void;
};

pub const HttpVerbKind = enum {
    get,
    post,
    patch,
    delete,
};

pub const OpenapiEndpointRow = struct {
    verb: HttpVerbKind = .get,
    route_path: []const u8,
    params_summary: []const u8 = "",
    auth_scope: []const u8 = "public",
    deprecated: bool = false,
};
```
