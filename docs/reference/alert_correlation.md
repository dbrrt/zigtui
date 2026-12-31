# AlertCorrelation

`AlertCorrelation`: grouped alert-storm cluster linking downstream symptom
alerts to a shared upstream deploy or infrastructure root cause.

![AlertCorrelation](../screenshots/alert_correlation.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAlertCorrelation(s: *Stage) !void {
    try s.widget(zui.ops.AlertCorrelation{
        .storm_title = "Storm #41",
        .upstream_cause = "pg-recipes:pool",
        .alerts = &.{
            .{ .alert_name = "PgPoolExhausted", .service = "pg-recipes", .confidence_pct = 98, .firing_count = 4, .role = .root_cause },
            .{ .alert_name = "Checkout5xxHigh", .service = "order-api", .confidence_pct = 93, .firing_count = 19, .role = .symptom },
            .{ .alert_name = "TicketLagP99", .service = "oven-bridge", .confidence_pct = 87, .firing_count = 11, .role = .symptom },
            .{ .alert_name = "PosRetrySpike", .service = "pos-edge", .confidence_pct = 81, .firing_count = 26, .role = .suppressed },
        },
    });
}
```

## Reference

From [`src/widget/alert_correlation.zig`](../../src/widget/alert_correlation.zig).

```zig
pub const AlertCorrelation = struct {
    storm_title: []const u8 = "Alert Storm Cluster",
    upstream_cause: []const u8 = "deploy/order-api@v2.9",
    alerts: []const CorrelatedAlertRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_confidence: bool = true,
    show_upstream_cause: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No correlated alerts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    suppressed_success_style: Style = Style.default.withFg(.green),
    symptom_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    root_danger_style: Style = Style.default.withFg(.red).withBold(),
    cause_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rolePrefix(r: CorrelatedAlertRole) []const u8;

    pub fn totalFirings(self: AlertCorrelation) u64;

    pub fn takeInspect(self: *AlertCorrelation) ?usize;

    pub fn handleKey(self: *AlertCorrelation, key: Key) bool;

    pub fn handleMouse(self: *AlertCorrelation, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AlertCorrelation, area: Rect, buf: *Buffer) void;
};

pub const CorrelatedAlertRole = enum {
    root_cause,
    symptom,
    suppressed,
};

pub const CorrelatedAlertRow = struct {
    alert_name: []const u8,
    service: []const u8,
    confidence_pct: u8 = 90,
    firing_count: u16 = 1,
    role: CorrelatedAlertRole = .symptom,
};
```
