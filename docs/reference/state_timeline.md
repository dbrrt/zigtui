# StateTimeline

`StateTimeline`: which state something was in, and when, in one lane for
each thing.

![StateTimeline](../screenshots/state_timeline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStateTimeline(s: *Stage) !void {
    try s.widget(zui.charts.StateTimeline{
        .from = 12,
        .to = 24,
        .ticks = &.{ "12", "15", "18", "21", "24" },
        .lanes = &.{
            .{ .name = "kitchen", .spans = &.{
                .{ .from = 12, .to = 17, .label = "open", .level = .success },
                .{ .from = 17, .to = 18.5, .label = "slow", .level = .warning },
                .{ .from = 18.5, .to = 23, .label = "open", .level = .success },
            } },
            .{ .name = "oven", .spans = &.{
                .{ .from = 12, .to = 15.5, .label = "hot", .level = .success },
                .{ .from = 15.5, .to = 17, .label = "broken", .level = .danger },
                .{ .from = 17, .to = 22, .label = "hot", .level = .success },
            } },
            .{ .name = "terrace", .spans = &.{
                .{ .from = 14, .to = 19, .label = "serving", .level = .info },
                .{ .from = 19, .to = 21, .label = "rain", .level = .neutral },
            } },
        },
    });
}
```

## Reference

From [`src/widget/state_timeline.zig`](../../src/widget/state_timeline.zig).

```zig
pub const StateTimeline = struct {
    lanes: []const StateLane = &.{},
    from: f64 = 0,
    to: f64 = 1,
    /// Titles spread evenly from the left to the right end.
    ticks: []const []const u8 = &.{},
    style: Style = .{},
    neutral_style: Style = Style.default.withFg(.white),
    label_style: Style = Style.default.withDim(),

    pub fn render(self: StateTimeline, area: Rect, buf: *Buffer) void;
};

pub const StateSpan = struct {
    from: f64,
    to: f64,
    /// Drawn in the span when there is room.
    label: []const u8 = "",
    level: Level = .neutral,
};

pub const StateLane = struct {
    name: []const u8 = "",
    spans: []const StateSpan = &.{},
};
```
