# IdleResourcesList

`IdleResourcesList`: unattached volumes, idle load balancers, and oversized
instances ranked by reclaimable monthly cloud savings.

![IdleResourcesList](../screenshots/idle_resources_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIdleResourcesList(s: *Stage) !void {
    try s.widget(zui.ops.IdleResourcesList{
        .title = "Cloud Waste: bistro",
        .resources = &.{
            .{ .resource_id = "vol-09a2-old-recipes", .kind = .unattached_vol, .idle_age = "38d", .savings_usd_mo = 420 },
            .{ .resource_id = "i-04c8-menu-ml-gpu", .kind = .oversized_vm, .idle_age = "14d", .savings_usd_mo = 890 },
            .{ .resource_id = "alb-staging-tacos", .kind = .idle_lb, .idle_age = "21d", .savings_usd_mo = 95 },
            .{ .resource_id = "snap-2024-pos-arch", .kind = .stale_snapshot, .idle_age = "190d", .savings_usd_mo = 65 },
        },
    });
}
```

## Reference

From [`src/widget/idle_resources_list.zig`](../../src/widget/idle_resources_list.zig).

```zig
pub const IdleResourcesList = struct {
    title: []const u8 = "Reclaimable Cloud Waste",
    resources: []const IdleResourceRow = &.{},
    selected: usize = 0,
    reclaim_requested: ?usize = null,
    show_ages: bool = true,
    show_kinds: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No idle cloud resources detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    savings_success_style: Style = Style.default.withFg(.green).withBold(),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: WasteResourceKind) []const u8;

    pub fn totalMonthlySavingsUsd(self: IdleResourcesList) u64;

    pub fn takeReclaim(self: *IdleResourcesList) ?usize;

    pub fn handleKey(self: *IdleResourcesList, key: Key) bool;

    pub fn handleMouse(self: *IdleResourcesList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IdleResourcesList, area: Rect, buf: *Buffer) void;
};

pub const WasteResourceKind = enum {
    unattached_vol,
    idle_lb,
    oversized_vm,
    stale_snapshot,
};

pub const IdleResourceRow = struct {
    resource_id: []const u8,
    kind: WasteResourceKind = .unattached_vol,
    idle_age: []const u8 = "21d",
    savings_usd_mo: u32 = 120,
};
```
