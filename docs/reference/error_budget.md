# ErrorBudget

`ErrorBudget`: how much of the errors a goal allows are used up, next to
how much of the time is over.

![ErrorBudget](../screenshots/error_budget.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawErrorBudget(s: *Stage) !void {
    try s.widget(zui.ops.ErrorBudget{
        .name = "Orders served in 20 minutes",
        .goal = 0.995,
        .good = 81_210,
        .total = 81_480,
        .elapsed = 0.42,
        .period = "30 days",
    });
}
```

## Reference

From [`src/widget/error_budget.zig`](../../src/widget/error_budget.zig).

```zig
pub const ErrorBudget = struct {
    name: []const u8 = "",
    /// The share that has to succeed, such as 0.999.
    goal: f64 = 0.999,
    good: u64 = 0,
    total: u64 = 0,
    /// How much of the period is over, 0 to 1.
    elapsed: f64 = 0,
    /// Such as `30 days`.
    period: []const u8 = "",
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    good_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),

    /// The part that is used, more than 1 when the goal is missed.
    pub fn spent(self: ErrorBudget) f64;

    /// How fast it is used. Above 1 it does not last for the period.
    pub fn burnRate(self: ErrorBudget) f64;

    pub fn render(self: ErrorBudget, area: Rect, buf: *Buffer) void;
};
```
