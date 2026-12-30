# AutocorrelationPlot

`AutocorrelationPlot`: lag stem correlogram (`ACF`/`PACF`) over `[-1, +1]`
with `±confidence_bound` significance threshold bands.

![AutocorrelationPlot](../screenshots/autocorrelation_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAutocorrelationPlot(s: *Stage) !void {
    try s.widget(zui.charts.AutocorrelationPlot{
        .title = "Daily Ramen Covers ACF",
        .confidence_bound = 0.24,
        .selected = 7,
        .lags = &.{ 1.0, 0.36, -0.08, -0.29, -0.24, -0.04, 0.31, 0.82, 0.28, -0.11, -0.27, -0.18, 0.09, 0.34, 0.74 },
    });
}
```

## Reference

From [`src/widget/autocorrelation_plot.zig`](../../src/widget/autocorrelation_plot.zig).

```zig
pub const AutocorrelationPlot = struct {
    title: []const u8 = "Autocorrelation",
    /// Correlation values for lag `0, 1, ..., N-1` in `[-1, +1]`.
    lags: []const f64 = &.{},
    /// `95%` confidence threshold (`1.96 / sqrt(T)`).
    confidence_bound: f64 = 0.25,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No lags",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    significant_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    noise_muted_style: Style = Style.default.withDim(),
    bound_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *AutocorrelationPlot, key: Key) bool;

    pub fn handleMouse(self: *AutocorrelationPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AutocorrelationPlot, area: Rect, buf: *Buffer) void;
};
```
