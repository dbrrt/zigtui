# AgentTree

`AgentTree`: a live tree of parent and delegated sub-agents with their
tasks, states and token totals.

![AgentTree](../screenshots/agent_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAgentTree(s: *Stage) !void {
    try s.widget(zui.ai.AgentTree{
        .focused = true,
        .selected = 2,
        .nodes = &.{
            .{ .name = "planner", .task = "investigate late soup", .level = 0, .status = .running, .tokens = 14_200, .elapsed_ms = 8_400 },
            .{ .name = "reader", .task = "src/orders.zig", .level = 1, .status = .done, .tokens = 3_100, .elapsed_ms = 900 },
            .{ .name = "tester", .task = "zig build test", .level = 1, .status = .running, .tokens = 5_800, .elapsed_ms = 4_200 },
            .{ .name = "reviewer", .task = "diff check", .level = 2, .status = .pending },
        },
    });
}
```

## Reference

From [`src/widget/agent_tree.zig`](../../src/widget/agent_tree.zig).

```zig
pub const AgentTree = struct {
    nodes: []const AgentNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    /// Advanced by `tick`.
    counter: usize = 0,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    guide_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),

    pub fn tick(self: *AgentTree) void;

    /// Arrow, paging, Home and End keys move the selection. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *AgentTree, key: Key, area: Rect) bool;

    /// A left press selects a node, and the wheel scrolls. Returns whether
    /// the event was consumed.
    pub fn handleMouse(self: *AgentTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AgentTree, area: Rect, buf: *Buffer) void;
};

pub const AgentNode = struct {
    name: []const u8,
    task: []const u8 = "",
    /// Nesting level under the root agent (`0` for root).
    level: u8 = 0,
    status: Status = .running,
    tokens: ?u64 = null,
    elapsed_ms: ?u64 = null,

    pub const Status = enum {
        pending,
        running,
        done,
        failed,
    };
};
```
