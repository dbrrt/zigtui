# PmuCounters

`PmuCounters`: hardware performance-counter tile set (`IPC`, branch miss `%`,
`L1`/`LLC` miss rate, stalled cycles) with utilization bars and targets.

![PmuCounters](../screenshots/pmu_counters.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPmuCounters(s: *Stage) !void {
    try s.widget(zui.dev.PmuCounters{
        .title = "PMU: whiskSimd",
        .cycles_per_sec_mhz = 4200,
        .counters = &.{
            .{ .label = "IPC (ret/cyc)", .value_text = "2.94", .target_text = ">2.5", .fill_pct = 74, .health = .healthy },
            .{ .label = "Branch Miss", .value_text = "2.8%", .target_text = "<1.5%", .fill_pct = 56, .health = .elevated },
            .{ .label = "L1D Miss", .value_text = "1.1%", .target_text = "<2.0%", .fill_pct = 28, .health = .healthy },
            .{ .label = "LLC / Backend Stall", .value_text = "24.6%", .target_text = "<8.0%", .fill_pct = 88, .health = .bottleneck },
        },
    });
}
```

## Reference

From [`src/widget/pmu_counters.zig`](../../src/widget/pmu_counters.zig).

```zig
pub const PmuCounters = struct {
    title: []const u8 = "PMU Hardware Counters",
    cycles_per_sec_mhz: u32 = 3800,
    counters: []const PmuCounterTile = &.{},
    selected: usize = 0,
    reset_requested: ?usize = null,
    show_bars: bool = true,
    show_targets: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No PMU counters sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    freq_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthBadge(h: PmuCounterHealth) []const u8;

    pub fn bottleneckCount(self: PmuCounters) usize;

    pub fn takeReset(self: *PmuCounters) ?usize;

    pub fn handleKey(self: *PmuCounters, key: Key) bool;

    pub fn handleMouse(self: *PmuCounters, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PmuCounters, area: Rect, buf: *Buffer) void;
};

pub const PmuCounterHealth = enum {
    healthy,
    elevated,
    bottleneck,
};

pub const PmuCounterTile = struct {
    label: []const u8,
    value_text: []const u8,
    target_text: []const u8 = "",
    fill_pct: u8 = 0,
    health: PmuCounterHealth = .healthy,
};
```
