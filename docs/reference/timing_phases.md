# TimingPhases

`TimingPhases`: one request step by step, each phase starting where the one
before it ended.

![TimingPhases](../screenshots/timing_phases.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTimingPhases(s: *Stage) !void {
    try s.widget(zui.net.TimingPhases{
        .phases = &.{
            .{ .name = "look up name", .ms = 8.4, .color = .cyan },
            .{ .name = "connect", .ms = 21, .color = .yellow },
            .{ .name = "secure", .ms = 34, .color = .magenta },
            .{ .name = "send", .ms = 0.6, .color = .blue },
            .{ .name = "wait", .ms = 118, .color = .green },
            .{ .name = "receive", .ms = 27, .color = .blue },
        },
    });
}
```

## Reference

From [`src/widget/timing_phases.zig`](../../src/widget/timing_phases.zig).

```zig
pub const TimingPhases = struct {
    phases: []const TimingPhase = &.{},
    show_total: bool = true,
    style: Style = .{},
    track_style: Style = Style.default.withDim(),

    /// All phases together.
    pub fn total(self: TimingPhases) f64;

    pub fn render(self: TimingPhases, area: Rect, buf: *Buffer) void;
};

pub const TimingPhase = struct {
    name: []const u8,
    ms: f64 = 0,
    color: Color = .blue,
};
```
