# CpuFreqBars

`CpuFreqBars`: per-core clock frequency and P-core/E-core utilization bars
with interactive governor cycling (`performance`, `schedutil`, `powersave`).

![CpuFreqBars](../screenshots/cpu_freq_bars.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCpuFreqBars(s: *Stage) !void {
    try s.widget(zui.sys.CpuFreqBars{
        .title = "KDS Host CPU Clocks",
        .governor = .schedutil,
        .cores = &.{
            .{ .core_label = "cpu0 (prep)", .tier = .p_core, .cur_mhz = 4850, .max_mhz = 5000, .boost_active = true },
            .{ .core_label = "cpu1 (pos)", .tier = .p_core, .cur_mhz = 3900, .max_mhz = 5000 },
            .{ .core_label = "cpu4 (sync)", .tier = .e_core, .cur_mhz = 1800, .max_mhz = 3200 },
        },
    });
}
```

## Reference

From [`src/widget/cpu_freq_bars.zig`](../../src/widget/cpu_freq_bars.zig).

```zig
pub const CpuFreqBars = struct {
    title: []const u8 = "CPU Frequency & Governors",
    governor: CpuGovernorKind = .schedutil,
    cores: []const CpuCoreFreqRow = &.{},
    selected: usize = 0,
    governor_changed: ?CpuGovernorKind = null,
    show_tier: bool = true,
    show_mhz: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CPU frequency cores reported",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    boost_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    pcore_info_style: Style = Style.default.withFg(.cyan).withBold(),
    ecore_success_style: Style = Style.default.withFg(.green),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn governorLabel(g: CpuGovernorKind) []const u8;

    pub fn tierBadge(t: CpuCoreTier) []const u8;

    pub fn boostedCount(self: CpuFreqBars) usize;

    pub fn takeGovernorChange(self: *CpuFreqBars) ?CpuGovernorKind;

    pub fn handleKey(self: *CpuFreqBars, key: Key) bool;

    pub fn handleMouse(self: *CpuFreqBars, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CpuFreqBars, area: Rect, buf: *Buffer) void;
};

pub const CpuGovernorKind = enum(u8) {
    performance = 0,
    schedutil = 1,
    powersave = 2,
};

pub const CpuCoreTier = enum {
    p_core,
    e_core,
};

pub const CpuCoreFreqRow = struct {
    core_label: []const u8,
    tier: CpuCoreTier = .p_core,
    cur_mhz: u32 = 0,
    max_mhz: u32 = 4000,
    boost_active: bool = false,
};
```
