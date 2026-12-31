# CfgGraph

`CfgGraph`: basic-block control-flow graph drawing entry, branch true/false
edges, loop back-edges, and dominators.

![CfgGraph](../screenshots/cfg_graph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCfgGraph(s: *Stage) !void {
    try s.widget(zui.dev.CfgGraph{
        .function_name = "CFG: whiskLoop",
        .blocks = &.{
            .{ .label = "%entry", .true_target = "%header", .inst_count = 3 },
            .{ .label = "%header", .dom_parent = "%entry", .true_target = "%body", .false_target = "%exit", .is_loop_header = true, .inst_count = 5 },
            .{ .label = "%body", .dom_parent = "%header", .true_target = "%header", .inst_count = 9 },
            .{ .label = "%exit", .dom_parent = "%header", .inst_count = 2 },
        },
    });
}
```

## Reference

From [`src/widget/cfg_graph.zig`](../../src/widget/cfg_graph.zig).

```zig
pub const CfgGraph = struct {
    function_name: []const u8 = "CFG: main",
    blocks: []const CfgBlockNode = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_dominators: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No basic blocks in CFG",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    true_success_style: Style = Style.default.withFg(.green).withBold(),
    false_danger_style: Style = Style.default.withFg(.red),
    loop_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    dom_info_style: Style = Style.default.withFg(.cyan),
    edge_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn loopCount(self: CfgGraph) usize;

    pub fn takeJump(self: *CfgGraph) ?usize;

    pub fn handleKey(self: *CfgGraph, key: Key) bool;

    pub fn handleMouse(self: *CfgGraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CfgGraph, area: Rect, buf: *Buffer) void;
};

pub const CfgBlockNode = struct {
    label: []const u8,
    dom_parent: []const u8 = "",
    true_target: []const u8 = "",
    false_target: []const u8 = "",
    is_loop_header: bool = false,
    inst_count: u16 = 0,
};
```
