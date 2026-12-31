# CanaryScorecard

`CanaryScorecard`: canary vs baseline metric comparison (`5xx %`, `p99 ms`,
CPU) with automated promote/rollback verdict bar.

![CanaryScorecard](../screenshots/canary_scorecard.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCanaryScorecard(s: *Stage) !void {
    try s.widget(zui.ops.CanaryScorecard{
        .rollout_name = "Canary: order-api v2.9",
        .score_pct = 93,
        .metrics = &.{
            .{ .metric_name = "HTTP 5xx", .baseline_val = "0.14%", .canary_val = "0.11%", .delta_label = "-0.03%", .weight_pct = 40, .verdict = .pass },
            .{ .metric_name = "Order p99", .baseline_val = "44ms", .canary_val = "49ms", .delta_label = "+5ms", .weight_pct = 30, .verdict = .warn },
            .{ .metric_name = "Pod CPU", .baseline_val = "41%", .canary_val = "39%", .delta_label = "-2%", .weight_pct = 15, .verdict = .pass },
            .{ .metric_name = "PG Pool Wait", .baseline_val = "2.1ms", .canary_val = "2.0ms", .delta_label = "-0.1ms", .weight_pct = 15, .verdict = .pass },
        },
    });
}
```

## Reference

From [`src/widget/canary_scorecard.zig`](../../src/widget/canary_scorecard.zig).

```zig
pub const CanaryScorecard = struct {
    rollout_name: []const u8 = "Canary: order-api v2.9",
    score_pct: u8 = 92,
    pass_threshold_pct: u8 = 85,
    metrics: []const CanaryMetricRow = &.{},
    selected: usize = 0,
    action_requested: ?CanaryDecision = null,
    show_deltas: bool = true,
    show_weights: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No canary metrics configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    hold_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    canary_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdict(self: CanaryScorecard) CanaryDecision;

    pub fn takeAction(self: *CanaryScorecard) ?CanaryDecision;

    pub fn handleKey(self: *CanaryScorecard, key: Key) bool;

    pub fn handleMouse(self: *CanaryScorecard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CanaryScorecard, area: Rect, buf: *Buffer) void;
};

pub const CanaryMetricVerdict = enum {
    pass,
    warn,
    fail,
};

pub const CanaryDecision = enum {
    promote,
    hold,
    rollback,
};

pub const CanaryMetricRow = struct {
    metric_name: []const u8,
    baseline_val: []const u8,
    canary_val: []const u8,
    delta_label: []const u8 = "+0%",
    weight_pct: u8 = 25,
    verdict: CanaryMetricVerdict = .pass,
};
```
