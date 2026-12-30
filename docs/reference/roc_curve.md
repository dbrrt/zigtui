# RocCurve

`RocCurve`: receiver operating characteristic plot of true-positive against
false-positive rate with diagonal baseline, AUC readout, and threshold cursor.

![RocCurve](../screenshots/roc_curve.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRocCurve(s: *Stage) !void {
    try s.widget(zui.charts.RocCurve{
        .label = "cover-no-show",
        .selected = 3,
        .points = &.{
            .{ .fpr = 0.00, .tpr = 0.00, .threshold = 0.99 },
            .{ .fpr = 0.06, .tpr = 0.58, .threshold = 0.80 },
            .{ .fpr = 0.14, .tpr = 0.81, .threshold = 0.62 },
            .{ .fpr = 0.25, .tpr = 0.91, .threshold = 0.45 },
            .{ .fpr = 0.50, .tpr = 0.97, .threshold = 0.25 },
            .{ .fpr = 1.00, .tpr = 1.00, .threshold = 0.00 },
        },
    });
}
```

## Reference

From [`src/widget/roc_curve.zig`](../../src/widget/roc_curve.zig).

```zig
pub const RocCurve = struct {
    label: []const u8 = "ROC",
    points: []const RocPoint = &.{},
    selected: usize = 0,
    show_baseline: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ROC points",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    curve_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Trapezoidal area under the curve across `points` ordered by FPR.
    pub fn auc(self: RocCurve) f64;

    /// Left/Right moves the threshold cursor along the ROC curve.
    pub fn handleKey(self: *RocCurve, key: Key) bool;

    pub fn handleMouse(self: *RocCurve, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RocCurve, area: Rect, buf: *Buffer) void;
};

pub const RocPoint = struct {
    fpr: f64,
    tpr: f64,
    threshold: f64 = 0.5,
};
```
