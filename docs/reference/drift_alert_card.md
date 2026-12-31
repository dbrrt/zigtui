# DriftAlertCard

`DriftAlertCard`: embedding and topic distribution shift monitor flagging
elevated Population Stability Index (`PSI`) scores and unindexed query clusters.

![DriftAlertCard](../screenshots/drift_alert_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDriftAlertCard(s: *Stage) !void {
    try s.widget(zui.ai.DriftAlertCard{
        .title = "Embedding Drift Monitor",
        .overall_psi = 0.27,
        .threshold_psi = 0.20,
        .selected = 0,
        .clusters = &.{
            .{ .topic = "koji_fermentation", .query_share_pct = 24.5, .psi_score = 0.34, .indexed = false },
            .{ .topic = "induction_wok_heat", .query_share_pct = 18.0, .psi_score = 0.22, .indexed = false },
            .{ .topic = "dry_aged_ribeye", .query_share_pct = 16.3, .psi_score = 0.14, .indexed = true },
            .{ .topic = "classic_mother_sauces", .query_share_pct = 41.2, .psi_score = 0.06, .indexed = true },
        },
    });
}
```

## Reference

From [`src/widget/drift_alert_card.zig`](../../src/widget/drift_alert_card.zig).

```zig
pub const DriftAlertCard = struct {
    title: []const u8 = "Embedding Drift Monitor",
    overall_psi: f64 = 0.0,
    threshold_psi: f64 = 0.20,
    clusters: []const DriftCluster = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No query clusters observed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stable_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    alert_danger_style: Style = Style.default.withFg(.red).withBold(),
    unindexed_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isDrifting(self: DriftAlertCard) bool;

    pub fn unindexedCount(self: DriftAlertCard) usize;

    pub fn handleKey(self: *DriftAlertCard, key: Key) bool;

    pub fn handleMouse(self: *DriftAlertCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DriftAlertCard, area: Rect, buf: *Buffer) void;
};

pub const DriftCluster = struct {
    topic: []const u8,
    query_share_pct: f64 = 0.0,
    psi_score: f64 = 0.0,
    indexed: bool = true,
};
```
