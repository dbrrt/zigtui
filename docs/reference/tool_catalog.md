# ToolCatalog

`ToolCatalog`: list of registered agent tools with enable switches,
permission policy badges (`auto`, `ask`, `deny`), and parameter summaries.

![ToolCatalog](../screenshots/tool_catalog.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawToolCatalog(s: *Stage) !void {
    try s.widget(zui.ai.ToolCatalog{
        .selected = 0,
        .tools = &.{
            .{ .name = "read_stock", .params = "(sku, depot)", .policy = .auto, .enabled = true },
            .{ .name = "place_order", .params = "(vendor, qty)", .policy = .ask, .enabled = true },
            .{ .name = "comp_table", .params = "(table, cents)", .policy = .ask, .enabled = false },
            .{ .name = "purge_ledger", .params = "(before_date)", .policy = .deny, .enabled = false },
        },
    });
}
```

## Reference

From [`src/widget/tool_catalog.zig`](../../src/widget/tool_catalog.zig).

```zig
pub const ToolCatalog = struct {
    tools: []const CatalogTool = &.{},
    show_header: bool = true,
    show_params: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No tools registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    auto_success_style: Style = Style.default.withFg(.green),
    ask_warning_style: Style = Style.default.withFg(.yellow),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    enabled_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: ToolCatalogAction, index: usize };

    /// Pending `toggle` or `cycle_policy` request, once.
    pub fn takeRequest(self: *ToolCatalog) ?Request;

    /// Space/Enter toggles `enabled`; `p` cycles the tool's permission policy.
    pub fn handleKey(self: *ToolCatalog, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ToolCatalog, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ToolCatalog, area: Rect, buf: *Buffer) void;
};

pub const ToolPolicy = enum { auto, ask, deny };

pub const ToolCatalogAction = enum { toggle, cycle_policy };

pub const CatalogTool = struct {
    name: []const u8,
    params: []const u8 = "",
    policy: ToolPolicy = .ask,
    enabled: bool = true,
};
```
