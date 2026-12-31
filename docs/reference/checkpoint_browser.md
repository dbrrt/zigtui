# CheckpointBrowser

`CheckpointBrowser`: training step checkpoints table showing evaluation
metric deltas, disk footprint, and promote/prune action requests.

![CheckpointBrowser](../screenshots/checkpoint_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCheckpointBrowser(s: *Stage) !void {
    try s.widget(zui.ai.CheckpointBrowser{
        .title = "Training Checkpoints",
        .selected = 2,
        .checkpoints = &.{
            .{ .step = 400, .eval_score = 0.79, .delta_score = 0.08, .size_mb = 320 },
            .{ .step = 800, .eval_score = 0.86, .delta_score = 0.07, .size_mb = 320 },
            .{ .step = 1200, .eval_score = 0.92, .delta_score = 0.06, .size_mb = 320, .promoted = true },
            .{ .step = 1600, .eval_score = 0.90, .delta_score = -0.02, .size_mb = 320 },
        },
    });
}
```

## Reference

From [`src/widget/checkpoint_browser.zig`](../../src/widget/checkpoint_browser.zig).

```zig
pub const CheckpointBrowser = struct {
    title: []const u8 = "Training Checkpoints",
    checkpoints: []const TrainingCheckpoint = &.{},
    selected: usize = 0,
    requested: ?CheckpointRequest = null,
    show_header: bool = true,
    empty_text: []const u8 = "No training checkpoints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    promoted_success_style: Style = Style.default.withFg(.green).withBold(),
    gain_info_style: Style = Style.default.withFg(.cyan),
    drop_danger_style: Style = Style.default.withFg(.red),
    size_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalDiskMb(self: CheckpointBrowser) u64;

    pub fn takeRequest(self: *CheckpointBrowser) ?CheckpointRequest;

    pub fn handleKey(self: *CheckpointBrowser, key: Key) bool;

    pub fn handleMouse(self: *CheckpointBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CheckpointBrowser, area: Rect, buf: *Buffer) void;
};

pub const CheckpointAction = enum {
    promote,
    prune,
};

pub const CheckpointRequest = struct {
    index: usize,
    action: CheckpointAction,
};

pub const TrainingCheckpoint = struct {
    step: u32,
    eval_score: f64,
    delta_score: f64 = 0.0,
    size_mb: u32 = 0,
    promoted: bool = false,
};
```
