# SubagentBoard

`SubagentBoard`: parallel subagent worker lanes with execution state,
current task, active tool badge, token usage, and inspect/stop requests.

![SubagentBoard](../screenshots/subagent_board.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSubagentBoard(s: *Stage) !void {
    try s.widget(zui.ai.SubagentBoard{
        .selected = 0,
        .lanes = &.{
            .{ .name = "pantry", .state = .running, .task = "audit flour lots", .active_tool = "sql", .tokens = 1_840 },
            .{ .name = "specials", .state = .thinking, .task = "cost autumn broth", .active_tool = "calc", .tokens = 920 },
            .{ .name = "allergen", .state = .waiting, .task = "verify sesame trace", .active_tool = "rag", .tokens = 610 },
            .{ .name = "prep-list", .state = .done, .task = "schedule morning prep", .tokens = 1_150 },
        },
    });
}
```

## Reference

From [`src/widget/subagent_board.zig`](../../src/widget/subagent_board.zig).

```zig
pub const SubagentBoard = struct {
    lanes: []const SubagentLane = &.{},
    show_header: bool = true,
    show_tools: bool = true,
    show_tokens: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No active subagents",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    running_info_style: Style = Style.default.withFg(.cyan).withBold(),
    thinking_accent_style: Style = Style.default.withFg(.magenta),
    waiting_warning_style: Style = Style.default.withFg(.yellow),
    done_success_style: Style = Style.default.withFg(.green),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: SubagentAction, index: usize };

    /// Pending `.inspect` or `.stop` request, once.
    pub fn takeRequest(self: *SubagentBoard) ?Request;

    /// Enter inspects the selected worker; `x` requests stopping it.
    pub fn handleKey(self: *SubagentBoard, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SubagentBoard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SubagentBoard, area: Rect, buf: *Buffer) void;
};

pub const SubagentState = enum { running, thinking, waiting, done, failed };

pub const SubagentAction = enum { inspect, stop };

pub const SubagentLane = struct {
    name: []const u8,
    state: SubagentState = .running,
    task: []const u8 = "",
    active_tool: []const u8 = "",
    tokens: u32 = 0,
};
```
