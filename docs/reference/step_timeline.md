# StepTimeline

`StepTimeline`: time-travel and reverse-debugging scrubber marking executed
calls, branches, syscalls, and bookmark snapshots.

![StepTimeline](../screenshots/step_timeline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStepTimeline(s: *Stage) !void {
    try s.widget(zui.dev.StepTimeline{
        .title = "Time-Travel Trace",
        .selected = 2,
        .events = &.{
            .{ .tick = 1020, .kind = .bookmark, .symbol = "snap:pre_emulsion", .detail = "62.0C" },
            .{ .tick = 1034, .kind = .call, .symbol = "sauce.whiskBatch", .detail = "n=64" },
            .{ .tick = 1044, .kind = .syscall, .symbol = "sys_write", .detail = "fd=4" },
            .{ .tick = 1051, .kind = .branch, .symbol = "whiskBatch+0x1c", .detail = "taken" },
        },
    });
}
```

## Reference

From [`src/widget/step_timeline.zig`](../../src/widget/step_timeline.zig).

```zig
pub const StepTimeline = struct {
    title: []const u8 = "Time-Travel Trace",
    events: []const TraceStepEvent = &.{},
    selected: usize = 0,
    seek_requested: ?usize = null,
    show_scrubber: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No recorded execution trace",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    call_info_style: Style = Style.default.withFg(.cyan),
    branch_warning_style: Style = Style.default.withFg(.yellow),
    syscall_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    bookmark_success_style: Style = Style.default.withFg(.green).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: TraceEventKind) []const u8;

    pub fn kindMarker(k: TraceEventKind) []const u8;

    pub fn takeSeek(self: *StepTimeline) ?usize;

    pub fn handleKey(self: *StepTimeline, key: Key) bool;

    pub fn handleMouse(self: *StepTimeline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StepTimeline, area: Rect, buf: *Buffer) void;
};

pub const TraceEventKind = enum {
    call,
    branch,
    syscall,
    bookmark,
};

pub const TraceStepEvent = struct {
    tick: u64,
    kind: TraceEventKind = .call,
    symbol: []const u8,
    detail: []const u8 = "",
};
```
