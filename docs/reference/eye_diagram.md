# EyeDiagram

`EyeDiagram`: overlaid 2-UI high-speed symbol transition traces revealing
vertical eye opening (noise margin) and timing crossing jitter.

![EyeDiagram](../screenshots/eye_diagram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEyeDiagram(s: *Stage) !void {
    try s.widget(zui.charts.EyeDiagram{
        .title = "Kitchen CAN-Bus Eye",
        .selected_trace = 0,
        .traces = &.{
            &.{ -0.95, -0.78, -0.22, 0.58, 0.92, 0.94, 0.72, 0.14, -0.62, -0.94 },
            &.{ 0.94, 0.75, 0.18, -0.60, -0.91, -0.93, -0.68, -0.10, 0.65, 0.93 },
            &.{ -0.92, -0.25, 0.62, 0.90, 0.91, 0.89, 0.88, 0.58, -0.18, -0.90 },
            &.{ 0.91, 0.22, -0.64, -0.89, -0.90, -0.88, -0.86, -0.55, 0.20, 0.89 },
            &.{ 0.90, 0.88, 0.86, 0.62, -0.15, -0.86, -0.91, -0.60, 0.19, 0.88 },
            &.{ -0.89, -0.87, -0.85, -0.58, 0.18, 0.87, 0.90, 0.56, -0.21, -0.88 },
        },
    });
}
```

## Reference

From [`src/widget/eye_diagram.zig`](../../src/widget/eye_diagram.zig).

```zig
pub const EyeDiagram = struct {
    title: []const u8 = "Eye Diagram",
    /// Symbol-synchronized voltage sweeps across `[0, 2 UI]`.
    traces: []const []const f64 = &.{},
    decision_threshold: f64 = 0,
    selected_trace: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No traces",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    trace_muted_style: Style = Style.default.withFg(.blue),
    focus_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    eye_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Vertical eye opening (`min_high - max_low`) at the `1.0 UI` center sample.
    pub fn eyeOpening(self: EyeDiagram) f64;

    pub fn handleKey(self: *EyeDiagram, key: Key) bool;

    pub fn handleMouse(self: *EyeDiagram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EyeDiagram, area: Rect, buf: *Buffer) void;
};
```
