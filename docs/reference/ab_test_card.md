# AbTestCard

`AbTestCard`: control vs variant lift confidence-interval chart with sample
sizes, p-values, zero-lift baseline, and statistical significance verdict.

![AbTestCard](../screenshots/ab_test_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAbTestCard(s: *Stage) !void {
    try s.widget(zui.charts.AbTestCard{
        .title = "Tasting Menu Checkout A/B",
        .selected = 1,
        .variants = &.{
            .{ .name = "Control", .visitors = 4800, .conversions = 240, .is_control = true },
            .{ .name = "1-Tap Pay", .visitors = 4760, .conversions = 295, .lift_pct = 23.9, .ci_low_pct = 9.2, .ci_high_pct = 38.6, .p_value = 0.003 },
            .{ .name = "Wine Pair", .visitors = 4720, .conversions = 259, .lift_pct = 9.7, .ci_low_pct = -3.4, .ci_high_pct = 22.8, .p_value = 0.14 },
            .{ .name = "Pre-Auth", .visitors = 4690, .conversions = 192, .lift_pct = -18.1, .ci_low_pct = -30.5, .ci_high_pct = -5.7, .p_value = 0.008 },
        },
    });
}
```

## Reference

From [`src/widget/ab_test_card.zig`](../../src/widget/ab_test_card.zig).

```zig
pub const AbTestCard = struct {
    title: []const u8 = "A/B Experiment",
    metric_name: []const u8 = "CVR",
    alpha: f64 = 0.05,
    variants: []const AbVariant = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No variants",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    axis_style: Style = Style.default.withDim(),
    win_success_style: Style = Style.default.withFg(.green).withBold(),
    lose_danger_style: Style = Style.default.withFg(.red).withBold(),
    control_info_style: Style = Style.default.withFg(.cyan),
    neutral_muted_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn conversionRatePct(v: AbVariant) f64;

    pub fn verdict(self: AbTestCard, v: AbVariant) AbVerdict;

    pub fn handleKey(self: *AbTestCard, key: Key) bool;

    pub fn handleMouse(self: *AbTestCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AbTestCard, area: Rect, buf: *Buffer) void;
};

pub const AbVerdict = enum {
    control,
    winner,
    loser,
    inconclusive,
};

pub const AbVariant = struct {
    name: []const u8,
    visitors: u64 = 0,
    conversions: u64 = 0,
    lift_pct: f64 = 0,
    ci_low_pct: f64 = 0,
    ci_high_pct: f64 = 0,
    p_value: f64 = 1.0,
    is_control: bool = false,
};
```
