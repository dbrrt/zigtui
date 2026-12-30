# BumpChart

`BumpChart`: how places in a ranking change from one round to the next.

![BumpChart](../screenshots/bump_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBumpChart(s: *Stage) !void {
    try s.widget(zui.charts.BumpChart{
        .selected = 2,
        .rounds = &.{ "May", "Jun", "Jul", "Aug", "Sep" },
        .lines = &.{
            .{ .label = "ramen", .places = &.{ 1, 1, 2, 2, 1 }, .color = .red },
            .{ .label = "rice", .places = &.{ 2, 3, 4, 4, 3 }, .color = .yellow },
            .{ .label = "ice tea", .places = &.{ 5, 4, 1, 1, 4 }, .color = .cyan },
            .{ .label = "soup", .places = &.{ 3, 5, 5, 5, 2 }, .color = .green },
            .{ .label = "bread", .places = &.{ 4, 2, 3, 3, 5 }, .color = .magenta },
        },
    });
}
```

## Reference

From [`src/widget/bump_chart.zig`](../../src/widget/bump_chart.zig).

```zig
pub const BumpChart = struct {
    lines: []const BumpLine = &.{},
    /// Titles of the rounds.
    rounds: []const []const u8 = &.{},
    /// The others are dim. The up and down keys go through the last places.
    selected: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    other_style: Style = Style.default.withDim(),

    /// The up and down keys select the next line in the last round, and
    /// Escape selects none.
    pub fn handleKey(self: *BumpChart, key: Key) bool;

    pub fn render(self: BumpChart, area: Rect, buf: *Buffer) void;
};

pub const BumpLine = struct {
    label: []const u8 = "",
    /// The place in each round, from 1 on. 0 when it was not in the ranking.
    places: []const u16 = &.{},
    color: Color = .blue,
};
```
