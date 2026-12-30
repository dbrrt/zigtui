# CohortTable

`CohortTable`: how many of those who started together are still there after
each period, the darker the more.

![CohortTable](../screenshots/cohort_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCohortTable(s: *Stage) !void {
    try s.widget(zui.charts.CohortTable{
        .periods = &.{ "1st", "2nd", "3rd", "4th", "5th", "6th" },
        .cohorts = &.{
            .{ .label = "April", .size = 420, .kept = &.{ 1, 0.61, 0.48, 0.43, 0.41, 0.4 } },
            .{ .label = "May", .size = 515, .kept = &.{ 1, 0.64, 0.52, 0.45, 0.44 } },
            .{ .label = "June", .size = 630, .kept = &.{ 1, 0.58, 0.41, 0.36 } },
            .{ .label = "July", .size = 1240, .kept = &.{ 1, 0.33, 0.21 } },
            .{ .label = "August", .size = 980, .kept = &.{ 1, 0.47 } },
            .{ .label = "September", .size = 560, .kept = &.{1} },
        },
    });
}
```

## Reference

From [`src/widget/cohort_table.zig`](../../src/widget/cohort_table.zig).

```zig
pub const CohortTable = struct {
    cohorts: []const Cohort = &.{},
    /// Titles of the periods.
    periods: []const []const u8 = &.{},
    offset: usize = 0,
    focused: bool = false,
    style: Style = .{},
    title_style: Style = Style.default.withDim(),
    /// The background of a cell at 1. Lower ones are nearer to black.
    color: Color = .{ .rgb = .{ .r = 40, .g = 130, .b = 220 } },

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *CohortTable, key: Key, area: Rect) bool;

    /// The wheel scrolls.
    pub fn handleMouse(self: *CohortTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CohortTable, area: Rect, buf: *Buffer) void;
};

pub const Cohort = struct {
    label: []const u8 = "",
    size: f64 = 0,
    /// The part that is left after each period, from 0 to 1.
    kept: []const f64 = &.{},
};
```
