# LossCurve

`LossCurve`: dual training and validation loss plot with best-checkpoint
pin, interactive step cursor, and learning-rate schedule strip.

![LossCurve](../screenshots/loss_curve.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLossCurve(s: *Stage) !void {
    try s.widget(zui.ai.LossCurve{
        .title = "Fine-Tuning Loss",
        .selected = 5,
        .points = &.{
            .{ .step = 100, .train_loss = 2.35, .val_loss = 2.42, .lr = 0.0001 },
            .{ .step = 200, .train_loss = 1.88, .val_loss = 1.96, .lr = 0.0003 },
            .{ .step = 300, .train_loss = 1.52, .val_loss = 1.61, .lr = 0.0003 },
            .{ .step = 400, .train_loss = 1.24, .val_loss = 1.38, .lr = 0.00025 },
            .{ .step = 500, .train_loss = 1.03, .val_loss = 1.21, .lr = 0.00018 },
            .{ .step = 600, .train_loss = 0.89, .val_loss = 1.11, .lr = 0.00012 },
            .{ .step = 700, .train_loss = 0.78, .val_loss = 1.14, .lr = 0.00006 },
            .{ .step = 800, .train_loss = 0.71, .val_loss = 1.18, .lr = 0.00002 },
        },
    });
}
```

## Reference

From [`src/widget/loss_curve.zig`](../../src/widget/loss_curve.zig).

```zig
pub const LossCurve = struct {
    title: []const u8 = "Fine-Tuning Loss",
    points: []const LossPoint = &.{},
    selected: usize = 0,
    show_lr: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No training loss points",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    train_info_style: Style = Style.default.withFg(.cyan),
    val_warning_style: Style = Style.default.withFg(.yellow),
    best_success_style: Style = Style.default.withFg(.green).withBold(),
    lr_accent_style: Style = Style.default.withFg(.magenta),
    axis_style: Style = Style.default.withDim(),
    cursor_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    pub fn bestValIndex(self: LossCurve) ?usize;

    pub fn handleKey(self: *LossCurve, key: Key) bool;

    pub fn handleMouse(self: *LossCurve, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LossCurve, area: Rect, buf: *Buffer) void;
};

pub const LossPoint = struct {
    step: u32,
    train_loss: f64,
    val_loss: f64,
    lr: f64 = 0.0,
};
```
