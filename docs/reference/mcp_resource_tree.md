# McpResourceTree

`McpResourceTree`: connected MCP server URI tree browsing exposed files,
database schemas, and active live-update subscriptions.

![McpResourceTree](../screenshots/mcp_resource_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMcpResourceTree(s: *Stage) !void {
    try s.widget(zui.ai.McpResourceTree{
        .title = "MCP Resources",
        .selected = 2,
        .resources = &.{
            .{ .uri = "mcp://pantry-srv", .label = "pantry-srv", .kind = .server },
            .{ .uri = "postgres://pantry/lots", .label = "schema: stock_lots", .mime = "sql", .depth = 1, .kind = .schema },
            .{ .uri = "pantry://tickets/live", .label = "tickets/live", .mime = "ndjson", .depth = 1, .kind = .stream, .subscribed = true },
            .{ .uri = "file:///recipes/turbot.md", .label = "turbot.md", .mime = "md", .depth = 1, .kind = .file },
        },
    });
}
```

## Reference

From [`src/widget/mcp_resource_tree.zig`](../../src/widget/mcp_resource_tree.zig).

```zig
pub const McpResourceTree = struct {
    title: []const u8 = "MCP Resources",
    resources: []const McpResource = &.{},
    selected: usize = 0,
    show_mime: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No MCP resources",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    server_info_style: Style = Style.default.withFg(.cyan).withBold(),
    schema_accent_style: Style = Style.default.withFg(.magenta),
    sub_success_style: Style = Style.default.withFg(.green).withBold(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn subscribedCount(self: McpResourceTree) usize;

    pub fn handleKey(self: *McpResourceTree, key: Key) bool;

    pub fn handleMouse(self: *McpResourceTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: McpResourceTree, area: Rect, buf: *Buffer) void;
};

pub const McpResourceKind = enum {
    server,
    file,
    schema,
    stream,
};

pub const McpResource = struct {
    uri: []const u8,
    label: []const u8 = "",
    mime: []const u8 = "",
    depth: u8 = 0,
    kind: McpResourceKind = .file,
    subscribed: bool = false,
};
```
