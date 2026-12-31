# CdcConnectors

`CdcConnectors`: change-data-capture connectors table tracking source LSN,
initial snapshot progress, streaming events/s, and task health status.

![CdcConnectors](../screenshots/cdc_connectors.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCdcConnectors(s: *Stage) !void {
    try s.widget(zui.db.CdcConnectors{
        .cluster_title = "CDC Connectors: debezium-eu",
        .connectors = &.{
            .{ .connector_name = "pg-orders-cdc", .source_lsn = "0/B420F0", .events_per_sec = 2_410, .state = .streaming },
            .{ .connector_name = "pg-pantry-init", .source_lsn = "0/A18000", .events_per_sec = 9_800, .snapshot_pct = 64, .state = .snapshotting },
            .{ .connector_name = "mysql-legacy-pos", .source_lsn = "bin.041", .events_per_sec = 0, .state = .failed },
        },
    });
}
```

## Reference

From [`src/widget/cdc_connectors.zig`](../../src/widget/cdc_connectors.zig).

```zig
pub const CdcConnectors = struct {
    cluster_title: []const u8 = "CDC Connectors: debezium-eu",
    connectors: []const CdcConnectorRow = &.{},
    selected: usize = 0,
    restart_requested: ?usize = null,
    show_lsn: bool = true,
    show_rates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CDC connectors deployed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stream_success_style: Style = Style.default.withFg(.green),
    snap_info_style: Style = Style.default.withFg(.cyan).withBold(),
    paused_warning_style: Style = Style.default.withFg(.yellow),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failedCount(self: CdcConnectors) usize;

    pub fn totalEventsPerSec(self: CdcConnectors) u64;

    pub fn takeRestart(self: *CdcConnectors) ?usize;

    pub fn handleKey(self: *CdcConnectors, key: Key) bool;

    pub fn handleMouse(self: *CdcConnectors, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CdcConnectors, area: Rect, buf: *Buffer) void;
};

pub const CdcConnectorState = enum {
    streaming,
    snapshotting,
    paused,
    failed,
};

pub const CdcConnectorRow = struct {
    connector_name: []const u8,
    source_lsn: []const u8 = "0/B420F0",
    events_per_sec: u32 = 1_420,
    snapshot_pct: u8 = 100,
    state: CdcConnectorState = .streaming,
};
```
