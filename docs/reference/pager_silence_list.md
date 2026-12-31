# PagerSilenceList

`PagerSilenceList`: active alert mute rules table showing matcher labels,
creator, reason ticket reference, muted alert count, and expiry countdown.

![PagerSilenceList](../screenshots/pager_silence_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPagerSilenceList(s: *Stage) !void {
    try s.widget(zui.ops.PagerSilenceList{
        .title = "Silences: bistro-pager",
        .silences = &.{
            .{ .matcher_expr = "host=~oven-n04.*", .creator = "kenji", .ticket_ref = "OPS-18", .expires_in = "8m", .muted_alerts = 3, .expiring_soon = true },
            .{ .matcher_expr = "job=menu-reindex", .creator = "sara", .ticket_ref = "OPS-21", .expires_in = "2h", .muted_alerts = 12, .expiring_soon = false },
            .{ .matcher_expr = "env=canary-tacos", .creator = "mateo", .ticket_ref = "OPS-24", .expires_in = "45m", .muted_alerts = 1, .expiring_soon = false },
            .{ .matcher_expr = "queue=loyalty-dlq", .creator = "camille", .ticket_ref = "OPS-25", .expires_in = "4h", .muted_alerts = 4, .expiring_soon = false },
        },
    });
}
```

## Reference

From [`src/widget/pager_silence_list.zig`](../../src/widget/pager_silence_list.zig).

```zig
pub const PagerSilenceList = struct {
    title: []const u8 = "Active Pager Silences",
    silences: []const PagerSilenceRow = &.{},
    selected: usize = 0,
    expire_requested: ?usize = null,
    show_tickets: bool = true,
    show_creators: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active alert silences",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    expiring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    heavy_danger_style: Style = Style.default.withFg(.red).withBold(),
    matcher_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalMutedAlerts(self: PagerSilenceList) u64;

    pub fn takeExpire(self: *PagerSilenceList) ?usize;

    pub fn handleKey(self: *PagerSilenceList, key: Key) bool;

    pub fn handleMouse(self: *PagerSilenceList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PagerSilenceList, area: Rect, buf: *Buffer) void;
};

pub const PagerSilenceRow = struct {
    matcher_expr: []const u8,
    creator: []const u8 = "oncall",
    ticket_ref: []const u8 = "INC-1",
    expires_in: []const u8 = "45m",
    muted_alerts: u16 = 0,
    expiring_soon: bool = false,
};
```
