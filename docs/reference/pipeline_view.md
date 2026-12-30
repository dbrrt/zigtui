# PipelineView

`PipelineView`: the stages of a build from left to right, with their jobs
below each other.

![PipelineView](../screenshots/pipeline_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPipelineView(s: *Stage) !void {
    try s.widget(zui.dev.PipelineView{
        .stage = 1,
        .job = 1,
        .stages = &.{
            .{ .name = "Build", .jobs = &.{
                .{ .name = "linux", .level = .success, .note = "1m 14s" },
                .{ .name = "macos", .level = .success, .note = "58s" },
            } },
            .{ .name = "Test", .jobs = &.{
                .{ .name = "unit", .level = .success, .note = "22s" },
                .{ .name = "kitchen", .level = .danger, .note = "3m 02s" },
                .{ .name = "fuzz", .running = true, .note = "4m" },
            } },
            .{ .name = "Deploy", .jobs = &.{
                .{ .name = "staging" },
                .{ .name = "production" },
            } },
        },
    });
}
```

## Reference

From [`src/widget/pipeline_view.zig`](../../src/widget/pipeline_view.zig).

```zig
pub const PipelineView = struct {
    stages: []const PipelineStage = &.{},
    stage: usize = 0,
    job: usize = 0,
    opened: ?Position = null,
    /// Columns of a stage. They scroll sideways when there is no room.
    stage_width: u16 = 18,
    focused: bool = true,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    line_style: Style = Style.default.withDim(),
    running_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    pub const Position = struct { stage: usize, job: usize };

    /// The job whose log to show, once.
    pub fn takeOpened(self: *PipelineView) ?Position;

    /// The arrow keys go from job to job, and Enter opens one.
    pub fn handleKey(self: *PipelineView, key: Key) bool;

    /// A click selects a job, and a double click opens it.
    pub fn handleMouse(self: *PipelineView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PipelineView, area: Rect, buf: *Buffer) void;
};

pub const PipelineJob = struct {
    name: []const u8,
    level: Level = .neutral,
    running: bool = false,
    /// Such as `1m 04s`.
    note: []const u8 = "",
};

pub const PipelineStage = struct { name: []const u8, jobs: []const PipelineJob = &.{} };
```
