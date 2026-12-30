# RolloutProgress

`RolloutProgress`: a new version taking over from the old one, instance
by instance, with the steps where it waits.

![RolloutProgress](../screenshots/rollout_progress.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRolloutProgress(s: *Stage) !void {
    try s.widget(zui.ops.RolloutProgress{
        .old_version = "kitchen 2.4.1",
        .new_version = "2.5.0",
        .total = 24,
        .ready = 9,
        .starting = 2,
        .failed = 1,
        .steps = &.{ .{ .percent = 5, .label = "canary" }, .{ .percent = 50, .label = "approve" }, .{ .percent = 100 } },
    });
}
```

## Reference

From [`src/widget/rollout_progress.zig`](../../src/widget/rollout_progress.zig).

```zig
pub const RolloutProgress = struct {
    old_version: []const u8 = "",
    new_version: []const u8 = "",
    /// Instances in all, and how many run the new version.
    total: u32 = 0,
    ready: u32 = 0,
    /// They run the new version, but do not answer yet.
    starting: u32 = 0,
    failed: u32 = 0,
    steps: []const RolloutStep = &.{},
    state: enum { running, paused, done, rolling_back } = .running,
    style: Style = .{},
    new_style: Style = Style.default.withFg(.green),
    starting_style: Style = Style.default.withFg(.yellow),
    failed_style: Style = Style.default.withFg(.red),
    old_style: Style = Style.default.withDim(),

    /// The step it is at, or null after the last one.
    pub fn currentStep(self: RolloutProgress) ?usize;

    pub fn render(self: RolloutProgress, area: Rect, buf: *Buffer) void;
};

pub const RolloutStep = struct {
    /// Up to how many percent of the instances.
    percent: u8,
    label: []const u8 = "",
};
```
