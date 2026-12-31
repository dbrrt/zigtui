# WarehouseCredits

`WarehouseCredits`: compute-warehouse credit burn by workload tag, showing
auto-suspend idle ratio `%` and spill-to-remote-storage warning flags.

![WarehouseCredits](../screenshots/warehouse_credits.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWarehouseCredits(s: *Stage) !void {
    try s.widget(zui.db.WarehouseCredits{
        .title = "Warehouse Credits: bistro-dw",
        .warehouses = &.{
            .{ .warehouse_name = "WH_DBT_HOURLY", .size_tier = "L", .credits_today_x10 = 412, .idle_pct = 9, .spilling_remote = true },
            .{ .warehouse_name = "WH_BI_FINANCE", .size_tier = "M", .credits_today_x10 = 185, .idle_pct = 18 },
            .{ .warehouse_name = "WH_CHEF_ADHOC", .size_tier = "S", .credits_today_x10 = 64, .idle_pct = 54 },
        },
    });
}
```

## Reference

From [`src/widget/warehouse_credits.zig`](../../src/widget/warehouse_credits.zig).

```zig
pub const WarehouseCredits = struct {
    title: []const u8 = "Warehouse Credits (Today)",
    warn_idle_pct: u8 = 35,
    warehouses: []const WarehouseBurnRow = &.{},
    selected: usize = 0,
    resize_requested: ?usize = null,
    show_idle_ratio: bool = true,
    show_size_tiers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No compute warehouses metered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    efficient_success_style: Style = Style.default.withFg(.green),
    idle_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    spill_danger_style: Style = Style.default.withFg(.red).withBold(),
    tier_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCreditsX10(self: WarehouseCredits) u64;

    pub fn spillingCount(self: WarehouseCredits) usize;

    pub fn takeResize(self: *WarehouseCredits) ?usize;

    pub fn handleKey(self: *WarehouseCredits, key: Key) bool;

    pub fn handleMouse(self: *WarehouseCredits, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WarehouseCredits, area: Rect, buf: *Buffer) void;
};

pub const WarehouseBurnRow = struct {
    warehouse_name: []const u8,
    size_tier: []const u8 = "M",
    credits_today_x10: u32 = 184,
    idle_pct: u8 = 14,
    spilling_remote: bool = false,
};
```
