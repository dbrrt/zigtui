# GpuMeter

`GpuMeter`: accelerator cards with compute utilization bar, VRAM footprint,
core temperature, and optional power draw.

![GpuMeter](../screenshots/gpu_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGpuMeter(s: *Stage) !void {
    try s.widget(zui.sys.GpuMeter{
        .devices = &.{
            .{ .name = "gpu0", .utilization = 0.84, .vram_used = 20 * 1024 * 1024 * 1024, .vram_total = 24 * 1024 * 1024 * 1024, .temp_c = 76, .watts = 245 },
            .{ .name = "gpu1", .utilization = 0.62, .vram_used = 14 * 1024 * 1024 * 1024, .vram_total = 24 * 1024 * 1024 * 1024, .temp_c = 68, .watts = 190 },
            .{ .name = "gpu2", .utilization = 0.96, .vram_used = 23 * 1024 * 1024 * 1024, .vram_total = 24 * 1024 * 1024 * 1024, .temp_c = 83, .watts = 290 },
        },
    });
}
```

## Reference

From [`src/widget/gpu_meter.zig`](../../src/widget/gpu_meter.zig).

```zig
pub const GpuMeter = struct {
    devices: []const GpuDevice = &.{},
    show_power: bool = true,
    style: Style = .{},
    compute_style: Style = Style.default.withFg(.green),
    vram_style: Style = Style.default.withFg(.cyan),
    hot_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: GpuMeter, area: Rect, buf: *Buffer) void;
};

pub const GpuDevice = struct {
    name: []const u8,
    /// Compute utilization from `0` to `1`.
    utilization: f64 = 0,
    vram_used: u64 = 0,
    vram_total: u64 = 0,
    temp_c: u16 = 0,
    watts: u16 = 0,
};
```
