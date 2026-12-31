# StackGraph

`StackGraph`: stacked-branches dependency ladder showing parent-child PR
chain, needs-restack flags, approval state, and sync order.

![StackGraph](../screenshots/stack_graph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStackGraph(s: *Stage) !void {
    try s.widget(zui.git.StackGraph{
        .title = "Stacked PR Chain",
        .trunk = "main",
        .stack = &.{
            .{ .branch = "feat/sauce-types", .pr_number = 412, .approved = true, .ahead = 2 },
            .{ .branch = "feat/brix-sensor", .pr_number = 413, .needs_restack = true, .ahead = 4 },
            .{ .branch = "feat/emulsion-pid", .pr_number = 414, .approved = true, .ahead = 3 },
            .{ .branch = "feat/plating-ui", .pr_number = 415, .ahead = 1 },
        },
    });
}
```

## Reference

From [`src/widget/stack_graph.zig`](../../src/widget/stack_graph.zig).

```zig
pub const StackGraph = struct {
    title: []const u8 = "Stacked PR Chain",
    trunk: []const u8 = "main",
    stack: []const StackBranchNode = &.{},
    selected: usize = 0,
    restack_requested: ?usize = null,
    show_pr_numbers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No stacked branches",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    restack_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pr_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    branch_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn restackCount(self: StackGraph) usize;

    pub fn takeRestack(self: *StackGraph) ?usize;

    pub fn handleKey(self: *StackGraph, key: Key) bool;

    pub fn handleMouse(self: *StackGraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StackGraph, area: Rect, buf: *Buffer) void;
};

pub const StackBranchNode = struct {
    branch: []const u8,
    pr_number: u32 = 0,
    needs_restack: bool = false,
    approved: bool = false,
    ahead: u16 = 0,
};
```
