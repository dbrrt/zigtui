# ChaosExperimentCard

`ChaosExperimentCard`: fault-injection control card (`latency`,
`packet_loss`, `pod_kill`, `disk_stress`) with blast-radius guard, abort key,
and experiment countdown timer.

![ChaosExperimentCard](../screenshots/chaos_experiment_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawChaosExperimentCard(s: *Stage) !void {
    try s.widget(zui.ops.ChaosExperimentCard{
        .experiment_title = "Chaos: dinner-rush",
        .elapsed_secs = 85,
        .duration_secs = 300,
        .faults = &.{
            .{ .kind = .latency, .target_selector = "app=order-api", .intensity = "+220ms", .affected_pods = 2, .max_blast_pods = 4, .active = true },
            .{ .kind = .packet_loss, .target_selector = "app=kds-sync", .intensity = "4.5%", .affected_pods = 2, .max_blast_pods = 3, .active = true },
            .{ .kind = .pod_kill, .target_selector = "app=oven-bridge", .intensity = "1/30s", .affected_pods = 3, .max_blast_pods = 2, .active = true },
            .{ .kind = .disk_stress, .target_selector = "app=pg-recipes", .intensity = "80MB/s", .affected_pods = 0, .max_blast_pods = 1, .active = false },
        },
    });
}
```

## Reference

From [`src/widget/chaos_experiment_card.zig`](../../src/widget/chaos_experiment_card.zig).

```zig
pub const ChaosExperimentCard = struct {
    experiment_title: []const u8 = "Chaos: checkout-resilience",
    elapsed_secs: u16 = 75,
    duration_secs: u16 = 300,
    faults: []const ChaosFaultStep = &.{},
    selected: usize = 0,
    abort_requested: bool = false,
    show_blast_radius: bool = true,
    show_timer: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No chaos faults armed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green),
    active_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    breach_danger_style: Style = Style.default.withFg(.red).withBold(),
    fault_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn faultTag(k: ChaosFaultKind) []const u8;

    pub fn blastBreachCount(self: ChaosExperimentCard) usize;

    pub fn takeAbort(self: *ChaosExperimentCard) bool;

    pub fn handleKey(self: *ChaosExperimentCard, key: Key) bool;

    pub fn handleMouse(self: *ChaosExperimentCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ChaosExperimentCard, area: Rect, buf: *Buffer) void;
};

pub const ChaosFaultKind = enum {
    latency,
    packet_loss,
    pod_kill,
    disk_stress,
};

pub const ChaosFaultStep = struct {
    kind: ChaosFaultKind = .latency,
    target_selector: []const u8,
    intensity: []const u8 = "+180ms",
    affected_pods: u16 = 2,
    max_blast_pods: u16 = 4,
    active: bool = true,
};
```
