# StopwatchLap

`StopwatchLap`: lap and split timer table highlighting fastest and slowest
laps with pace deltas against the average lap.

![StopwatchLap](../screenshots/stopwatch_lap.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStopwatchLap(s: *Stage) !void {
    try s.widget(zui.StopwatchLap{
        .running = true,
        .elapsed_ms = 248_400,
        .selected = 1,
        .laps = &.{
            .{ .number = 1, .lap_ms = 62_100, .label = "mise" },
            .{ .number = 2, .lap_ms = 54_800, .label = "boil" },
            .{ .number = 3, .lap_ms = 69_500, .label = "plate" },
            .{ .number = 4, .lap_ms = 62_000, .label = "pass" },
        },
    });
}
```

## Reference

From [`src/widget/stopwatch_lap.zig`](../../src/widget/stopwatch_lap.zig).

```zig
pub const StopwatchLap = struct {
    laps: []const LapEntry = &.{},
    elapsed_ms: u64 = 0,
    running: bool = false,
    show_header: bool = true,
    show_deltas: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?StopwatchAction = null,
    empty_text: []const u8 = "No laps recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fast_success_style: Style = Style.default.withFg(.green).withBold(),
    slow_danger_style: Style = Style.default.withFg(.red).withBold(),
    running_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Pending timer action (`toggle`, `lap`, `reset`), once.
    pub fn takeRequest(self: *StopwatchLap) ?StopwatchAction;

    /// Space/Enter toggles start/pause; `l` records a lap; `r` resets.
    pub fn handleKey(self: *StopwatchLap, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *StopwatchLap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StopwatchLap, area: Rect, buf: *Buffer) void;
};

pub const StopwatchAction = enum { toggle, lap, reset };

pub const LapEntry = struct {
    number: u32,
    lap_ms: u64,
    label: []const u8 = "",
};
```
