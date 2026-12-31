# ResourceQuotaTable

`ResourceQuotaTable`: namespace CPU, memory, GPU, and object-count quota
table with hard limits and request utilization bars.

![ResourceQuotaTable](../screenshots/resource_quota_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawResourceQuotaTable(s: *Stage) !void {
    try s.widget(zui.ops.ResourceQuotaTable{
        .namespace_title = "Quota: kitchen-prod",
        .warn_pct = 80,
        .quotas = &.{
            .{ .resource_name = "requests.cpu", .used_amount = 29, .hard_limit = 32, .unit = "c" },
            .{ .resource_name = "limits.mem", .used_amount = 54, .hard_limit = 64, .unit = "G" },
            .{ .resource_name = "nvidia/gpu", .used_amount = 4, .hard_limit = 4 },
            .{ .resource_name = "pods", .used_amount = 48, .hard_limit = 120 },
        },
    });
}
```

## Reference

From [`src/widget/resource_quota_table.zig`](../../src/widget/resource_quota_table.zig).

```zig
pub const ResourceQuotaTable = struct {
    namespace_title: []const u8 = "ResourceQuota: prod",
    warn_pct: u8 = 80,
    quotas: []const NamespaceQuotaRow = &.{},
    selected: usize = 0,
    bump_requested: ?usize = null,
    show_percentages: bool = true,
    show_raw_limits: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No namespace quotas defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    near_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    exhausted_danger_style: Style = Style.default.withFg(.red).withBold(),
    stat_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rowPct(q: NamespaceQuotaRow) u32;

    pub fn pressuredCount(self: ResourceQuotaTable) usize;

    pub fn takeBump(self: *ResourceQuotaTable) ?usize;

    pub fn handleKey(self: *ResourceQuotaTable, key: Key) bool;

    pub fn handleMouse(self: *ResourceQuotaTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ResourceQuotaTable, area: Rect, buf: *Buffer) void;
};

pub const NamespaceQuotaRow = struct {
    resource_name: []const u8,
    used_amount: u32 = 0,
    hard_limit: u32 = 100,
    unit: []const u8 = "",
};
```
