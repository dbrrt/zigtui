# ReservationCoverage

`ReservationCoverage`: committed-use / savings-plan coverage and utilization
bars alongside on-demand spillover share.

![ReservationCoverage](../screenshots/reservation_coverage.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReservationCoverage(s: *Stage) !void {
    try s.widget(zui.ops.ReservationCoverage{
        .title = "RI & Savings Plans",
        .target_coverage_pct = 75,
        .pools = &.{
            .{ .pool_name = "Compute SP (eu)", .coverage_pct = 86, .utilization_pct = 98, .spillover_label = "$920 OD" },
            .{ .pool_name = "RDS RI (recipes)", .coverage_pct = 62, .utilization_pct = 100, .spillover_label = "$3.1k OD" },
            .{ .pool_name = "ElastiCache (pos)", .coverage_pct = 91, .utilization_pct = 74, .spillover_label = "$140 OD" },
            .{ .pool_name = "Compute SP (us)", .coverage_pct = 78, .utilization_pct = 95, .spillover_label = "$1.2k OD" },
        },
    });
}
```

## Reference

From [`src/widget/reservation_coverage.zig`](../../src/widget/reservation_coverage.zig).

```zig
pub const ReservationCoverage = struct {
    title: []const u8 = "RI & Savings Plan Coverage",
    target_coverage_pct: u8 = 75,
    pools: []const CommitmentPoolRow = &.{},
    selected: usize = 0,
    purchase_requested: ?usize = null,
    show_utilization: bool = true,
    show_spillover: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No commitment pools tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    covered_success_style: Style = Style.default.withFg(.green).withBold(),
    low_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    underutil_danger_style: Style = Style.default.withFg(.red).withBold(),
    pool_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn underCoveredCount(self: ReservationCoverage) usize;

    pub fn takePurchase(self: *ReservationCoverage) ?usize;

    pub fn handleKey(self: *ReservationCoverage, key: Key) bool;

    pub fn handleMouse(self: *ReservationCoverage, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReservationCoverage, area: Rect, buf: *Buffer) void;
};

pub const CommitmentPoolRow = struct {
    pool_name: []const u8,
    coverage_pct: u8 = 78,
    utilization_pct: u8 = 96,
    spillover_label: []const u8 = "$1.4k OD",
};
```
