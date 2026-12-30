# VarianceBridge

`VarianceBridge`: horizontal plan-to-actual waterfall decomposition bars
highlighting favorable (`+`) and unfavorable (`-`) driver deltas.

![VarianceBridge](../screenshots/variance_bridge.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVarianceBridge(s: *Stage) !void {
    try s.widget(zui.charts.VarianceBridge{
        .title = "Gross Profit Bridge ($k)",
        .plan_label = "Budget",
        .actual_label = "Actual",
        .plan_value = 140,
        .unit = "k",
        .selected = 1,
        .drivers = &.{
            .{ .label = "Covers", .delta = 24 },
            .{ .label = "Seafood", .delta = -15 },
            .{ .label = "Wine Mix", .delta = 11 },
            .{ .label = "Overtime", .delta = -7 },
        },
    });
}
```

## Reference

From [`src/widget/variance_bridge.zig`](../../src/widget/variance_bridge.zig).

```zig
pub const VarianceBridge = struct {
    title: []const u8 = "Variance Bridge",
    plan_label: []const u8 = "Plan",
    actual_label: []const u8 = "Actual",
    plan_value: f64 = 0,
    drivers: []const VarianceDriver = &.{},
    unit: []const u8 = "",
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No variance",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    anchor_info_style: Style = Style.default.withFg(.cyan).withBold(),
    favorable_success_style: Style = Style.default.withFg(.green).withBold(),
    adverse_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn actualValue(self: VarianceBridge) f64;

    pub fn rowCount(self: VarianceBridge) usize;

    pub fn handleKey(self: *VarianceBridge, key: Key) bool;

    pub fn handleMouse(self: *VarianceBridge, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VarianceBridge, area: Rect, buf: *Buffer) void;
};

pub const VarianceDriver = struct {
    label: []const u8,
    delta: f64,
};
```
