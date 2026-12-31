# BootBlameChart

`BootBlameChart`: system boot critical-chain waterfall (`systemd-analyze`)
ranking firmware, loader, kernel, initrd, and userspace unit durations.

![BootBlameChart](../screenshots/boot_blame_chart.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBootBlameChart(s: *Stage) !void {
    try s.widget(zui.sys.BootBlameChart{
        .title = "KDS Kiosk Boot Critical Chain",
        .total_boot_ms = 6800,
        .spans = &.{
            .{ .phase = .firmware, .unit_name = "uefi-fastboot", .offset_ms = 0, .duration_ms = 1400, .critical_chain = true },
            .{ .phase = .kernel, .unit_name = "vmlinuz-rt", .offset_ms = 1400, .duration_ms = 1100 },
            .{ .phase = .userspace, .unit_name = "bistro-kds.service", .offset_ms = 3600, .duration_ms = 2900, .critical_chain = true },
        },
    });
}
```

## Reference

From [`src/widget/boot_blame_chart.zig`](../../src/widget/boot_blame_chart.zig).

```zig
pub const BootBlameChart = struct {
    title: []const u8 = "Boot Critical Chain (systemd-analyze)",
    total_boot_ms: u32 = 10000,
    spans: []const BootUnitSpanRow = &.{},
    selected: usize = 0,
    inspect_unit_requested: ?usize = null,
    show_phase: bool = true,
    show_offset: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No boot timing spans recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    slow_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    phase_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn phaseTag(p: BootPhaseKind) []const u8;

    pub fn criticalCount(self: BootBlameChart) usize;

    pub fn effectiveHorizonMs(self: BootBlameChart) u32;

    pub fn takeInspectUnit(self: *BootBlameChart) ?usize;

    pub fn handleKey(self: *BootBlameChart, key: Key) bool;

    pub fn handleMouse(self: *BootBlameChart, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BootBlameChart, area: Rect, buf: *Buffer) void;
};

pub const BootPhaseKind = enum {
    firmware,
    loader,
    kernel,
    initrd,
    userspace,
};

pub const BootUnitSpanRow = struct {
    phase: BootPhaseKind = .userspace,
    unit_name: []const u8,
    offset_ms: u32 = 0,
    duration_ms: u32 = 0,
    critical_chain: bool = false,
};
```
