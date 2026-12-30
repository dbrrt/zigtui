# DrawdownChart

`DrawdownChart`: underwater peak-to-trough percentage equity drawdown curve
(`<= 0%`) highlighting the deepest drawdown trough (`✕`) and recovery.

![DrawdownChart](../screenshots/drawdown_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDrawdownChart(s: *Stage) !void {
    try s.widget(zui.charts.DrawdownChart{
        .title = "Pantry Commodity NAV DD",
        .selected = 7,
        .equity = &.{ 100, 105, 111, 114, 109, 103, 97, 94, 99, 104, 108, 113, 116, 112, 115, 119 },
    });
}
```

## Reference

From [`src/widget/drawdown_chart.zig`](../../src/widget/drawdown_chart.zig).

```zig
pub const DrawdownChart = struct {
    title: []const u8 = "Drawdown",
    /// Cumulative equity or NAV series (`> 0`).
    equity: []const f64 = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No equity",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_danger_style: Style = Style.default.withFg(.red).withBold(),
    fill_warning_style: Style = Style.default.withFg(.yellow),
    trough_marker_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn computeDrawdowns(self: DrawdownChart, out: *[max_pts]f64) struct { len: usize, trough_idx: usize, max_dd_pct: f64 };

    pub fn handleKey(self: *DrawdownChart, key: Key) bool;

    pub fn handleMouse(self: *DrawdownChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DrawdownChart, area: Rect, buf: *Buffer) void;
};
```
