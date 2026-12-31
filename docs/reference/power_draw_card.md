# PowerDrawCard

`PowerDrawCard`: package, core, GPU, DRAM, and peripheral wattage breakdown
(`RAPL`/`powermetrics`) with power-limit caps and energy sparklines.

![PowerDrawCard](../screenshots/power_draw_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPowerDrawCard(s: *Stage) !void {
    try s.widget(zui.sys.PowerDrawCard{
        .title = "RAPL Wattage: bistro-node1",
        .domains = &.{
            .{ .domain = .package, .name = "soc-pkg0", .watts_mw = 63800, .cap_mw = 65000, .sparkline = "░▒▓██", .capped = true },
            .{ .domain = .cpu_core, .name = "pp0-cores", .watts_mw = 44200, .cap_mw = 55000, .sparkline = "░▒▓▓▓" },
            .{ .domain = .dram, .name = "ddr5-ecc", .watts_mw = 6900, .cap_mw = 15000, .sparkline = "░░▒░░" },
        },
    });
}
```

## Reference

From [`src/widget/power_draw_card.zig`](../../src/widget/power_draw_card.zig).

```zig
pub const PowerDrawCard = struct {
    title: []const u8 = "RAPL Power Domains",
    domains: []const PowerDomainRow = &.{},
    selected: usize = 0,
    reset_energy_requested: ?usize = null,
    show_spark: bool = true,
    show_caps: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No RAPL power domains readable",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green).withBold(),
    near_cap_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    capped_danger_style: Style = Style.default.withFg(.red).withBold(),
    domain_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn domainTag(k: RaplDomainKind) []const u8;

    pub fn cappedCount(self: PowerDrawCard) usize;

    pub fn totalWattsWhole(self: PowerDrawCard) u32;

    pub fn takeEnergyReset(self: *PowerDrawCard) ?usize;

    pub fn handleKey(self: *PowerDrawCard, key: Key) bool;

    pub fn handleMouse(self: *PowerDrawCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PowerDrawCard, area: Rect, buf: *Buffer) void;
};

pub const RaplDomainKind = enum {
    package,
    cpu_core,
    gpu_soc,
    dram,
    peripheral,
};

pub const PowerDomainRow = struct {
    domain: RaplDomainKind = .package,
    name: []const u8,
    watts_mw: u32 = 0,
    cap_mw: u32 = 65000,
    sparkline: []const u8 = "",
    capped: bool = false,
};
```
