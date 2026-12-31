# CarbonFootprintCard

`CarbonFootprintCard`: regional workload power (`kWh`) and grid carbon
intensity (`gCO2eq/kWh`) breakdown with low-carbon batch window hint.

![CarbonFootprintCard](../screenshots/carbon_footprint_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCarbonFootprintCard(s: *Stage) !void {
    try s.widget(zui.ops.CarbonFootprintCard{
        .card_title = "Carbon: bistro-fleet",
        .regions = &.{
            .{ .region_code = "eu-north-1 (hydro)", .power_kwh = 520, .intensity_gco2 = 28, .low_carbon_window = "all-day" },
            .{ .region_code = "eu-west-3 (nuclear)", .power_kwh = 460, .intensity_gco2 = 54, .low_carbon_window = "00-08Z" },
            .{ .region_code = "us-west-2 (mixed)", .power_kwh = 390, .intensity_gco2 = 165, .low_carbon_window = "18-23Z" },
            .{ .region_code = "us-east-1 (batch)", .power_kwh = 410, .intensity_gco2 = 355, .low_carbon_window = "03-07Z" },
        },
    });
}
```

## Reference

From [`src/widget/carbon_footprint_card.zig`](../../src/widget/carbon_footprint_card.zig).

```zig
pub const CarbonFootprintCard = struct {
    card_title: []const u8 = "Grid Carbon Telemetry",
    high_intensity_gco2: u16 = 300,
    regions: []const RegionCarbonRow = &.{},
    selected: usize = 0,
    shift_requested: ?usize = null,
    show_kwh: bool = true,
    show_windows: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No regional carbon telemetry",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green).withBold(),
    moderate_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    dirty_danger_style: Style = Style.default.withFg(.red).withBold(),
    window_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalEmissionsKg(self: CarbonFootprintCard) u64;

    pub fn takeShift(self: *CarbonFootprintCard) ?usize;

    pub fn handleKey(self: *CarbonFootprintCard, key: Key) bool;

    pub fn handleMouse(self: *CarbonFootprintCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CarbonFootprintCard, area: Rect, buf: *Buffer) void;
};

pub const RegionCarbonRow = struct {
    region_code: []const u8,
    power_kwh: u32 = 420,
    intensity_gco2: u16 = 85,
    low_carbon_window: []const u8 = "02-06Z",
};
```
