# McpPromptList

`McpPromptList`: server-advertised MCP prompt templates listing server
namespace, required argument chips, description preview, and invoke requests.

![McpPromptList](../screenshots/mcp_prompt_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMcpPromptList(s: *Stage) !void {
    try s.widget(zui.ai.McpPromptList{
        .title = "MCP Prompts",
        .selected = 0,
        .items = &.{
            .{ .server = "cellar", .name = "pair-course", .required_args = &.{ "dish", "course" }, .description = "Match vintage bottles from cellar inventory." },
            .{ .server = "pantry", .name = "cost-portion", .required_args = &.{"recipe_id"}, .description = "Compute per-plate food cost percentage." },
            .{ .server = "prep", .name = "scale-batch", .required_args = &.{ "recipe", "covers" }, .description = "Scale yields and station prep lead times." },
        },
    });
}
```

## Reference

From [`src/widget/mcp_prompt_list.zig`](../../src/widget/mcp_prompt_list.zig).

```zig
pub const McpPromptList = struct {
    title: []const u8 = "MCP Prompts",
    items: []const McpPromptItem = &.{},
    selected: usize = 0,
    invoke_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No MCP prompts advertised",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    server_info_style: Style = Style.default.withFg(.magenta),
    prompt_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    arg_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInvoke(self: *McpPromptList) ?usize;

    pub fn handleKey(self: *McpPromptList, key: Key) bool;

    pub fn handleMouse(self: *McpPromptList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: McpPromptList, area: Rect, buf: *Buffer) void;
};

pub const McpPromptItem = struct {
    server: []const u8,
    name: []const u8,
    required_args: []const []const u8 = &.{},
    description: []const u8 = "",
};
```
