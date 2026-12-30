# CumulativeFlow

`CumulativeFlow`: stacked workflow-stage bands (`Done` at bottom through
`WIP` and `Ready`) revealing work-in-progress expansion across time steps.

![CumulativeFlow](../screenshots/cumulative_flow.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCumulativeFlow(s: *Stage) !void {
    try s.widget(zui.charts.CumulativeFlow{
        .title = "Dinner Ticket Flow",
        .selected_stage = 2,
        .selected_step = 4,
        .stages = &.{
            .{ .name = "Served", .counts = &.{ 4, 12, 22, 34, 48, 62, 78 } },
            .{ .name = "Plating", .counts = &.{ 3, 5, 7, 8, 7, 5, 4 } },
            .{ .name = "Firing", .counts = &.{ 7, 11, 16, 19, 17, 12, 8 } },
            .{ .name = "Queued", .counts = &.{ 14, 16, 14, 11, 8, 5, 2 } },
        },
    });
}
```

## Reference

From [`src/widget/cumulative_flow.zig`](../../src/widget/cumulative_flow.zig).

```zig
pub const CumulativeFlow = struct {
    title: []const u8 = "Cumulative Flow",
    /// Workflow stages ordered bottom-to-top (e.g. `Done`, `QA`, `In Progress`, `Ready`).
    stages: []const CfdStage = &.{},
    selected_stage: usize = 0,
    selected_step: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No flow data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green),
    review_accent_style: Style = Style.default.withFg(.cyan),
    wip_warning_style: Style = Style.default.withFg(.yellow),
    queue_info_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *CumulativeFlow, key: Key) bool;

    pub fn handleMouse(self: *CumulativeFlow, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CumulativeFlow, area: Rect, buf: *Buffer) void;
};

pub const CfdStage = struct {
    name: []const u8,
    /// Cumulative or stage item counts at each time step (`>= 0`).
    counts: []const f64,
};
```
