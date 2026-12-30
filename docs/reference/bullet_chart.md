# BulletChart

`BulletChart`: a value against its goal, with the ranges that count as bad,
fair and good behind it.

![BulletChart](../screenshots/bullet_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBulletChart(s: *Stage) !void {
    try s.widget(zui.charts.BulletChart{
        .bullets = &.{
            .{ .label = "covers", .value = 148, .goal = 160, .max = 200, .ranges = &.{ 80, 140 } },
            .{ .label = "bill", .value = 34, .goal = 30, .max = 45, .ranges = &.{ 18, 28 }, .unit = "€" },
            .{ .label = "tips", .value = 9, .goal = 12, .max = 16, .ranges = &.{ 5, 10 }, .unit = "%" },
            .{ .label = "reviews", .value = 4.6, .goal = 4.5, .max = 5, .ranges = &.{ 3, 4 }, .unit = "★" },
            .{ .label = "waste", .value = 12, .max = 60, .ranges = &.{ 15, 30 }, .unit = "kg" },
        },
    });
}
```

## Reference

From [`src/widget/bullet_chart.zig`](../../src/widget/bullet_chart.zig).

```zig
pub const BulletChart = struct {
    bullets: []const Bullet = &.{},
    style: Style = .{},
    /// The value once it reached the goal.
    good_style: Style = Style.default.withFg(.green),
    value_style: Style = Style.default.withFg(.blue),
    goal_style: Style = Style.default.withFg(.red),
    range_style: Style = Style.default.withDim(),

    pub fn render(self: BulletChart, area: Rect, buf: *Buffer) void;
};

pub const Bullet = struct {
    label: []const u8 = "",
    value: f64 = 0,
    goal: ?f64 = null,
    max: f64 = 100,
    /// Where one range ends and the next one starts, from low to high.
    ranges: []const f64 = &.{},
    unit: []const u8 = "",
};
```
