# ResidualPlot

`ResidualPlot`: fitted-value vs residual regression diagnostic scatter with
zero baseline, sigma threshold guides, and high-leverage outlier markers.

![ResidualPlot](../screenshots/residual_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawResidualPlot(s: *Stage) !void {
    try s.widget(zui.charts.ResidualPlot{
        .title = "Prep Time Residuals",
        .selected = 5,
        .points = &.{
            .{ .fitted = 6, .residual = 0.3, .leverage = 0.12 },
            .{ .fitted = 9, .residual = -0.5, .leverage = 0.10 },
            .{ .fitted = 12, .residual = 0.4, .leverage = 0.14 },
            .{ .fitted = 15, .residual = -0.2, .leverage = 0.11 },
            .{ .fitted = 18, .residual = 0.7, .leverage = 0.16 },
            .{ .fitted = 21, .residual = 3.9, .leverage = 0.24 },
            .{ .fitted = 25, .residual = -0.8, .leverage = 0.19 },
            .{ .fitted = 30, .residual = 0.6, .leverage = 0.52 },
        },
    });
}
```

## Reference

From [`src/widget/residual_plot.zig`](../../src/widget/residual_plot.zig).

```zig
pub const ResidualPlot = struct {
    title: []const u8 = "Residuals",
    points: []const ResidualPoint = &.{},
    /// Standardized residual multiple flagging outliers (`|e| > outlier_sigma * RMSE`).
    outlier_sigma: f64 = 2.0,
    leverage_threshold: f64 = 0.4,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No residuals",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    inlier_accent_style: Style = Style.default.withFg(.cyan),
    outlier_danger_style: Style = Style.default.withFg(.red).withBold(),
    leverage_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rmse(self: ResidualPlot) f64;

    pub fn handleKey(self: *ResidualPlot, key: Key) bool;

    pub fn handleMouse(self: *ResidualPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ResidualPlot, area: Rect, buf: *Buffer) void;
};

pub const ResidualPoint = struct {
    fitted: f64,
    residual: f64,
    /// Hat-matrix leverage in `[0, 1]`; points above `leverage_threshold` are flagged.
    leverage: f64 = 0,
};
```
