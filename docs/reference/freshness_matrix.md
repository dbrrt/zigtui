# FreshnessMatrix

`FreshnessMatrix`: source and mart tables ranked by last-loaded age against
expected cadence and staleness SLA threshold (`FRESH` / `WARN` / `STALE`).

![FreshnessMatrix](../screenshots/freshness_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFreshnessMatrix(s: *Stage) !void {
    try s.widget(zui.db.FreshnessMatrix{
        .title = "Source & Mart Freshness",
        .tables = &.{
            .{ .table_name = "raw.pos_orders", .age_label = "3m", .sla_label = "15m", .cadence_tag = "5m", .state = .fresh },
            .{ .table_name = "mart.kitchen_prep", .age_label = "52m", .sla_label = "60m", .cadence_tag = "30m", .state = .approaching_sla },
            .{ .table_name = "raw.supplier_invoices", .age_label = "7h40m", .sla_label = "4h", .cadence_tag = "1h", .state = .stale_breach },
        },
    });
}
```

## Reference

From [`src/widget/freshness_matrix.zig`](../../src/widget/freshness_matrix.zig).

```zig
pub const FreshnessMatrix = struct {
    title: []const u8 = "Source & Mart Freshness",
    tables: []const TableFreshnessRow = &.{},
    selected: usize = 0,
    refresh_requested: ?usize = null,
    show_sla: bool = true,
    show_cadence: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No tables monitored for freshness",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fresh_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    cadence_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn staleCount(self: FreshnessMatrix) usize;

    pub fn takeRefresh(self: *FreshnessMatrix) ?usize;

    pub fn handleKey(self: *FreshnessMatrix, key: Key) bool;

    pub fn handleMouse(self: *FreshnessMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FreshnessMatrix, area: Rect, buf: *Buffer) void;
};

pub const TableFreshnessState = enum {
    fresh,
    approaching_sla,
    stale_breach,
};

pub const TableFreshnessRow = struct {
    table_name: []const u8,
    age_label: []const u8 = "12m",
    sla_label: []const u8 = "60m",
    cadence_tag: []const u8 = "15m",
    state: TableFreshnessState = .fresh,
};
```
