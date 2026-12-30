# RetentionCurve

`RetentionCurve`: Day-N survival percentage curves (`0%..100%`) comparing
onboarding or dining cohorts across elapsed retention periods.

![RetentionCurve](../screenshots/retention_curve.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRetentionCurve(s: *Stage) !void {
    try s.widget(zui.charts.RetentionCurve{
        .title = "Diner Cohort Retention",
        .periods = &.{ "D0", "D7", "D14", "D30", "D60", "D90" },
        .selected_cohort = 0,
        .selected_period = 3,
        .cohorts = &.{
            .{ .name = "Omakase", .pct = &.{ 100, 78, 68, 61, 56, 53 } },
            .{ .name = "Ramen Bar", .pct = &.{ 100, 64, 51, 43, 38, 35 } },
            .{ .name = "Delivery", .pct = &.{ 100, 46, 31, 22, 17, 15 } },
        },
    });
}
```

## Reference

From [`src/widget/retention_curve.zig`](../../src/widget/retention_curve.zig).

```zig
pub const RetentionCurve = struct {
    title: []const u8 = "Retention",
    cohorts: []const RetentionCohort = &.{},
    periods: []const []const u8 = &.{},
    selected_cohort: usize = 0,
    selected_period: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No cohorts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_success_style: Style = Style.default.withFg(.green).withBold(),
    tertiary_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *RetentionCurve, key: Key) bool;

    pub fn handleMouse(self: *RetentionCurve, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RetentionCurve, area: Rect, buf: *Buffer) void;
};

pub const RetentionCohort = struct {
    name: []const u8,
    /// Retention percentages (`0..100`) from `D0` onward.
    pct: []const f64,
};
```
