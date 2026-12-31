# HpaScalerCard

`HpaScalerCard`: horizontal/vertical autoscaler card plotting current vs
target replica count, min/max guardrails, metric triggers, and cooldown.

![HpaScalerCard](../screenshots/hpa_scaler_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHpaScalerCard(s: *Stage) !void {
    try s.widget(zui.ops.HpaScalerCard{
        .workload_title = "HPA: dinner-rush-api",
        .min_replicas = 2,
        .current_replicas = 5,
        .target_replicas = 9,
        .max_replicas = 12,
        .cooldown_secs = 45,
        .mode = .scaling_up,
        .triggers = &.{
            .{ .metric_name = "cpu_util", .current_val = 84, .target_val = 65, .unit = "%" },
            .{ .metric_name = "orders_rps", .current_val = 460, .target_val = 320, .unit = "/s" },
            .{ .metric_name = "queue_ms", .current_val = 95, .target_val = 120, .unit = "ms" },
        },
    });
}
```

## Reference

From [`src/widget/hpa_scaler_card.zig`](../../src/widget/hpa_scaler_card.zig).

```zig
pub const HpaScalerCard = struct {
    workload_title: []const u8 = "HPA: api-deployment",
    min_replicas: u16 = 2,
    current_replicas: u16 = 4,
    target_replicas: u16 = 6,
    max_replicas: u16 = 12,
    cooldown_secs: u16 = 45,
    mode: ScalerMode = .scaling_up,
    triggers: []const AutoscalerTrigger = &.{},
    selected: usize = 0,
    override_requested: bool = false,
    show_replica_bar: bool = true,
    show_cooldown: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    steady_success_style: Style = Style.default.withFg(.green).withBold(),
    scale_info_style: Style = Style.default.withFg(.cyan).withBold(),
    hot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cap_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeBadge(m: ScalerMode) []const u8;

    pub fn visibleRowCount(self: HpaScalerCard) usize;

    pub fn takeOverride(self: *HpaScalerCard) bool;

    pub fn handleKey(self: *HpaScalerCard, key: Key) bool;

    pub fn handleMouse(self: *HpaScalerCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HpaScalerCard, area: Rect, buf: *Buffer) void;
};

pub const ScalerMode = enum {
    steady,
    scaling_up,
    scaling_down,
    cooldown,
};

pub const AutoscalerTrigger = struct {
    metric_name: []const u8,
    current_val: u32 = 0,
    target_val: u32 = 100,
    unit: []const u8 = "%",
};
```
