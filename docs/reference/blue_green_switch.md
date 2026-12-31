# BlueGreenSwitch

`BlueGreenSwitch`: dual-environment slot card comparing active `Blue` and
staged `Green` versions, health probes, warm-up readiness, and swap action.

![BlueGreenSwitch](../screenshots/blue_green_switch.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBlueGreenSwitch(s: *Stage) !void {
    try s.widget(zui.ops.BlueGreenSwitch{
        .service_name = "Blue/Green: kds-router",
        .active_slot = .blue,
        .focused_slot = .green,
        .blue = .{ .version = "v2.8.4", .ready_pods = 6, .desired_pods = 6, .probe_ok = true, .smoke_passed = true, .p95_ms = 19 },
        .green = .{ .version = "v2.9.0", .ready_pods = 6, .desired_pods = 6, .probe_ok = true, .smoke_passed = true, .p95_ms = 17 },
    });
}
```

## Reference

From [`src/widget/blue_green_switch.zig`](../../src/widget/blue_green_switch.zig).

```zig
pub const BlueGreenSwitch = struct {
    service_name: []const u8 = "Blue/Green: checkout-svc",
    active_slot: DeployColorSlot = .blue,
    focused_slot: DeployColorSlot = .green,
    blue: SlotEnvironment = .{ .version = "v2.8.4" },
    green: SlotEnvironment = .{ .version = "v2.9.0" },
    swap_requested: bool = false,
    show_probes: bool = true,
    show_latency: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green).withBold(),
    staged_info_style: Style = Style.default.withFg(.cyan).withBold(),
    unready_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stagedEnv(self: BlueGreenSwitch) SlotEnvironment;

    pub fn canSafeSwap(self: BlueGreenSwitch) bool;

    pub fn takeSwap(self: *BlueGreenSwitch) bool;

    pub fn handleKey(self: *BlueGreenSwitch, key: Key) bool;

    pub fn handleMouse(self: *BlueGreenSwitch, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BlueGreenSwitch, area: Rect, buf: *Buffer) void;
};

pub const DeployColorSlot = enum {
    blue,
    green,
};

pub const SlotEnvironment = struct {
    version: []const u8,
    ready_pods: u16 = 6,
    desired_pods: u16 = 6,
    probe_ok: bool = true,
    smoke_passed: bool = true,
    p95_ms: u16 = 22,
};
```
