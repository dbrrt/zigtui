# RetryBudgetMeter

`RetryBudgetMeter`: client-side retry amplification gauge comparing primary
request RPS, retry ratio `%` against budget cap, and circuit-breaker trips.

![RetryBudgetMeter](../screenshots/retry_budget_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRetryBudgetMeter(s: *Stage) !void {
    try s.widget(zui.net.RetryBudgetMeter{
        .title = "Client Retry Budgets",
        .upstreams = &.{
            .{ .upstream_name = "orders-rpc", .primary_rps = 340, .retry_ratio_pct = 3, .budget_cap_pct = 20, .circuit_trips = 0 },
            .{ .upstream_name = "sommelier-ai", .primary_rps = 95, .retry_ratio_pct = 18, .budget_cap_pct = 20, .circuit_trips = 0 },
            .{ .upstream_name = "card-gateway", .primary_rps = 62, .retry_ratio_pct = 26, .budget_cap_pct = 20, .circuit_trips = 3 },
        },
    });
}
```

## Reference

From [`src/widget/retry_budget_meter.zig`](../../src/widget/retry_budget_meter.zig).

```zig
pub const RetryBudgetMeter = struct {
    title: []const u8 = "Client Retry Budgets",
    upstreams: []const UpstreamRetryRow = &.{},
    selected: usize = 0,
    trip_reset_requested: ?usize = null,
    show_rps: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No upstream retry budgets",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    within_success_style: Style = Style.default.withFg(.green),
    amplified_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    tripped_danger_style: Style = Style.default.withFg(.red).withBold(),
    rps_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn exhaustedCount(self: RetryBudgetMeter) usize;

    pub fn takeTripReset(self: *RetryBudgetMeter) ?usize;

    pub fn handleKey(self: *RetryBudgetMeter, key: Key) bool;

    pub fn handleMouse(self: *RetryBudgetMeter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RetryBudgetMeter, area: Rect, buf: *Buffer) void;
};

pub const UpstreamRetryRow = struct {
    upstream_name: []const u8,
    primary_rps: u32 = 120,
    retry_ratio_pct: u8 = 4,
    budget_cap_pct: u8 = 20,
    circuit_trips: u16 = 0,
};
```
