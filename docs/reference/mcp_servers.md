# McpServers

`McpServers`: Model Context Protocol servers with their transport, exposed
tools, ping time, and Space to turn each one on or off.

![McpServers](../screenshots/mcp_servers.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMcpServers(s: *Stage) !void {
    const enabled = try s.once([_]bool{ true, true, true, false });
    try s.widget(zui.ai.McpServers{
        .enabled = enabled,
        .selected = 1,
        .servers = &.{
            .{ .name = "kitchen-db", .transport = .stdio, .tools = 9, .resources = 3, .latency_ms = 12, .detail = "orders & pantry" },
            .{ .name = "reservations", .transport = .http, .tools = 5, .latency_ms = 48, .detail = "tables & waitlist" },
            .{ .name = "supplier-api", .transport = .sse, .status = .failed, .tools = 4, .detail = "502 bad gateway" },
            .{ .name = "wine-notes", .transport = .stdio, .tools = 6, .resources = 12 },
        },
    });
}
```

## Reference

From [`src/widget/mcp_servers.zig`](../../src/widget/mcp_servers.zig).

```zig
pub const McpServers = struct {
    servers: []const McpServer = &.{},
    /// Which servers are enabled; all of them when empty.
    enabled: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, reconnect: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *McpServers) ?Request;

    /// Tools exposed across enabled, connected servers.
    pub fn activeTools(self: McpServers) u64;

    /// Space enables or disables a server, `r` asks to reconnect, and Enter
    /// inspects its tools.
    pub fn handleKey(self: *McpServers, key: Key, area: Rect) bool;

    /// Clicking the leading mark toggles a server, a double click inspects it,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *McpServers, event: MouseEvent, area: Rect) bool;

    pub fn render(self: McpServers, area: Rect, buf: *Buffer) void;
};

pub const McpServer = struct {
    name: []const u8,
    transport: enum { stdio, sse, http } = .stdio,
    status: enum { connected, starting, failed } = .connected,
    tools: u32 = 0,
    resources: u32 = 0,
    latency_ms: u64 = 0,
    detail: []const u8 = "",
};
```
