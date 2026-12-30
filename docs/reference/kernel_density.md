# KernelDensity

`KernelDensity`: smoothed continuous Gaussian kernel-density curves overlaid
across one or more sample distributions with a movable probe cursor.

![KernelDensity](../screenshots/kernel_density.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKernelDensity(s: *Stage) !void {
    try s.widget(zui.charts.KernelDensity{
        .title = "Check Size ($)",
        .cursor_ratio = 0.55,
        .series = &.{
            .{ .name = "Lunch", .samples = &.{ 18, 21, 22, 24, 25, 26, 28, 31, 34 } },
            .{ .name = "Dinner", .samples = &.{ 36, 40, 42, 45, 46, 49, 52, 56, 62 } },
        },
    });
}
```

## Reference

From [`src/widget/kernel_density.zig`](../../src/widget/kernel_density.zig).

```zig
pub const KernelDensity = struct {
    title: []const u8 = "KDE",
    series: []const KdeSeries = &.{},
    selected_series: usize = 0,
    /// Normalized cursor position in `[0.0, 1.0]` across the domain.
    cursor_ratio: f64 = 0.5,
    show_header: bool = true,
    empty_text: []const u8 = "No samples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn handleKey(self: *KernelDensity, key: Key) bool;

    pub fn handleMouse(self: *KernelDensity, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KernelDensity, area: Rect, buf: *Buffer) void;
};

pub const KdeSeries = struct {
    name: []const u8,
    samples: []const f64,
    /// `0` auto-selects a rule-of-thumb Gaussian bandwidth.
    bandwidth: f64 = 0,
};
```
