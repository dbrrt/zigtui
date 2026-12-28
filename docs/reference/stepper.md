# Stepper

`Stepper`: the steps of a process, and how far it is.

![Stepper](../screenshots/stepper.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStepper(s: *Stage) !void {
    const steps = [_]zui.Step{ .{ .label = "Cart" }, .{ .label = "Pay", .detail = "waiting for the card" }, .{ .label = "Eat" } };
    try s.widget(zui.Stepper{ .steps = &steps, .current = 1, .direction = .vertical });
}
```

## Reference

From [`src/widget/stepper.zig`](../../src/widget/stepper.zig).

```zig
pub const Stepper = struct {
    steps: []const Step,
    /// The step at work. Those before it are done, and all of them once this
    /// is past the last.
    current: usize = 0,
    direction: geometry.Direction = .horizontal,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    accent_style: Style = Style.default.withFg(.blue).withBold(),
    error_style: Style = Style.default.withFg(.red),
    disabled_style: Style = Style.default.withDim(),

    pub fn height(self: Stepper) u16;

    pub fn render(self: Stepper, area: Rect, buf: *Buffer) void;
};

pub const Step = struct {
    label: []const u8,
    /// A second line, in a vertical stepper.
    detail: []const u8 = "",
    failed: bool = false,
};
```
