# FramePacingBar

`FramePacingBar`: real-time frame budget timeline (`16.6ms` / `8.3ms`)
coloring update, layout, render, and terminal flush slices with jank flags.

![FramePacingBar](../screenshots/frame_pacing_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFramePacingBar(s: *Stage) !void {
    try s.widget(zui.dev.FramePacingBar{
        .title = "Frame Pacing: bistro-tui",
        .budget_us = 16667,
        .frames = &.{
            .{ .frame_no = 1042, .update_us = 1900, .layout_us = 2100, .render_us = 4400, .flush_us = 2800 },
            .{ .frame_no = 1043, .update_us = 5800, .layout_us = 3900, .render_us = 7100, .flush_us = 3600 },
            .{ .frame_no = 1044, .update_us = 2200, .layout_us = 2400, .render_us = 5100, .flush_us = 3100 },
            .{ .frame_no = 1045, .update_us = 1600, .layout_us = 1800, .render_us = 3900, .flush_us = 2400 },
        },
    });
}
```

## Reference

From [`src/widget/frame_pacing_bar.zig`](../../src/widget/frame_pacing_bar.zig).

```zig
pub const FramePacingBar = struct {
    title: []const u8 = "Frame Pacing",
    budget_us: u32 = 16667,
    frames: []const FrameSampleRow = &.{},
    selected: usize = 0,
    capture_requested: ?usize = null,
    show_budget_line: bool = true,
    show_legend: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No frame timing samples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    update_info_style: Style = Style.default.withFg(.cyan),
    layout_accent_style: Style = Style.default.withFg(.magenta),
    render_success_style: Style = Style.default.withFg(.green),
    flush_warning_style: Style = Style.default.withFg(.yellow),
    jank_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn frameTotalUs(f: FrameSampleRow) u64;

    pub fn droppedCount(self: FramePacingBar) usize;

    pub fn takeCapture(self: *FramePacingBar) ?usize;

    pub fn handleKey(self: *FramePacingBar, key: Key) bool;

    pub fn handleMouse(self: *FramePacingBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FramePacingBar, area: Rect, buf: *Buffer) void;
};

pub const FrameSampleRow = struct {
    frame_no: u32,
    update_us: u32 = 0,
    layout_us: u32 = 0,
    render_us: u32 = 0,
    flush_us: u32 = 0,
};
```
