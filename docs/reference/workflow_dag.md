# WorkflowDag

`WorkflowDag`: directed multi-agent step graph surfacing completed, active,
branched, retried, and pending workflow nodes alongside dependency edges.

![WorkflowDag](../screenshots/workflow_dag.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWorkflowDag(s: *Stage) !void {
    try s.widget(zui.ai.WorkflowDag{
        .title = "Tasting Menu DAG",
        .selected = 2,
        .nodes = &.{
            .{ .id = "n1", .label = "Parse Dietary Brief", .agent = "intake", .latency_ms = 210, .state = .completed },
            .{ .id = "n2", .label = "Query Seasonal Pantry", .agent = "rag", .depends_on = "n1", .depth = 1, .latency_ms = 340, .state = .branched },
            .{ .id = "n3", .label = "Price Wine Flight", .agent = "somm", .depends_on = "n2", .depth = 2, .attempts = 2, .latency_ms = 620, .state = .retried },
            .{ .id = "n4", .label = "Compose Menu Card", .agent = "chef", .depends_on = "n3", .depth = 2, .state = .active },
        },
    });
}
```

## Reference

From [`src/widget/workflow_dag.zig`](../../src/widget/workflow_dag.zig).

```zig
pub const WorkflowDag = struct {
    title: []const u8 = "Workflow DAG",
    nodes: []const DagNode = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No workflow nodes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    branch_info_style: Style = Style.default.withFg(.magenta),
    retry_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pending_muted_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn completedCount(self: WorkflowDag) usize;

    pub fn retryCount(self: WorkflowDag) usize;

    pub fn handleKey(self: *WorkflowDag, key: Key) bool;

    pub fn handleMouse(self: *WorkflowDag, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WorkflowDag, area: Rect, buf: *Buffer) void;
};

pub const DagNodeState = enum {
    completed,
    active,
    branched,
    retried,
    pending,
};

pub const DagNode = struct {
    id: []const u8,
    label: []const u8,
    agent: []const u8 = "",
    depends_on: []const u8 = "",
    depth: u8 = 0,
    attempts: u8 = 1,
    latency_ms: u32 = 0,
    state: DagNodeState = .pending,
};
```
