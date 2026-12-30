# BurndownChart

`BurndownChart`: remaining effort curve plotted against an ideal linear
glidepath with `▲`/`▼` scope-change markers.

![BurndownChart](../screenshots/burndown_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBurndownChart(s: *Stage) !void {
    try s.widget(zui.charts.BurndownChart{
        .title = "Mise en Place Sprint",
        .total_steps = 7,
        .selected = 4,
        .steps = &.{
            .{ .label = "D1", .remaining = 56 },
            .{ .label = "D2", .remaining = 47 },
            .{ .label = "D3", .remaining = 44, .scope_delta = 5 },
            .{ .label = "D4", .remaining = 33 },
            .{ .label = "D5", .remaining = 22 },
            .{ .label = "D6", .remaining = 12, .scope_delta = -2 },
        },
    });
}
```

## Reference

From [`src/widget/burndown_chart.zig`](../../src/widget/burndown_chart.zig).

```zig
pub const BurndownChart = struct {
    title: []const u8 = "Burndown",
    steps: []const BurndownStep = &.{},
    /// Total periods in the iteration (`0` uses `steps.len - 1`).
    total_steps: usize = 0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No burndown",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    remaining_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ideal_muted_style: Style = Style.default.withDim(),
    creep_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cut_success_style: Style = Style.default.withFg(.green).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *BurndownChart, key: Key) bool;

    pub fn handleMouse(self: *BurndownChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BurndownChart, area: Rect, buf: *Buffer) void;
};

pub const BurndownStep = struct {
    label: []const u8 = "",
    remaining: f64,
    /// Scope added (`> 0`) or removed (`< 0`) during this period.
    scope_delta: f64 = 0,
};
```
