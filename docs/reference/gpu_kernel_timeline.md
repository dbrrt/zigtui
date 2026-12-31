# GpuKernelTimeline

`GpuKernelTimeline`: compute stream and queue waterfall showing kernel
launches, host-device DMA transfers, barriers, and SM occupancy `%`.

![GpuKernelTimeline](../screenshots/gpu_kernel_timeline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGpuKernelTimeline(s: *Stage) !void {
    try s.widget(zui.dev.GpuKernelTimeline{
        .device_name = "GPU0: sauce-compute",
        .window_us = 1000,
        .events = &.{
            .{ .stream_name = "s0", .label = "h2d_brix", .kind = .h2d_copy, .start_us = 0, .duration_us = 160, .occupancy_pct = 0 },
            .{ .stream_name = "s0", .label = "whiskF32", .kind = .kernel, .start_us = 160, .duration_us = 480, .occupancy_pct = 88 },
            .{ .stream_name = "s1", .label = "reduceHeat", .kind = .kernel, .start_us = 280, .duration_us = 340, .occupancy_pct = 34 },
            .{ .stream_name = "s0", .label = "d2h_glaze", .kind = .d2h_copy, .start_us = 660, .duration_us = 220, .occupancy_pct = 0 },
        },
    });
}
```

## Reference

From [`src/widget/gpu_kernel_timeline.zig`](../../src/widget/gpu_kernel_timeline.zig).

```zig
pub const GpuKernelTimeline = struct {
    device_name: []const u8 = "GPU0 Compute Streams",
    window_us: u32 = 1000,
    events: []const GpuStreamEvent = &.{},
    selected: usize = 0,
    profile_requested: ?usize = null,
    show_occupancy: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GPU stream events",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    kernel_success_style: Style = Style.default.withFg(.green).withBold(),
    h2d_info_style: Style = Style.default.withFg(.cyan),
    d2h_accent_style: Style = Style.default.withFg(.magenta),
    barrier_warning_style: Style = Style.default.withFg(.yellow),
    low_occ_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: GpuEventKind) []const u8;

    pub fn kernelCount(self: GpuKernelTimeline) usize;

    pub fn takeProfile(self: *GpuKernelTimeline) ?usize;

    pub fn handleKey(self: *GpuKernelTimeline, key: Key) bool;

    pub fn handleMouse(self: *GpuKernelTimeline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GpuKernelTimeline, area: Rect, buf: *Buffer) void;
};

pub const GpuEventKind = enum {
    kernel,
    h2d_copy,
    d2h_copy,
    barrier,
};

pub const GpuStreamEvent = struct {
    stream_name: []const u8,
    label: []const u8,
    kind: GpuEventKind = .kernel,
    start_us: u32 = 0,
    duration_us: u32 = 1,
    occupancy_pct: u8 = 0,
};
```
