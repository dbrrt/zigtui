# StatusPageEditor

`StatusPageEditor`: public status-page composer setting component
severities (`operational`..`major_outage`) and subscriber incident note.

![StatusPageEditor](../screenshots/status_page_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStatusPageEditor(s: *Stage) !void {
    try s.widget(zui.ops.StatusPageEditor{
        .page_title = "Status: status.bistro.io",
        .subscriber_note = "Mitigating PG connection saturation during dinner rush.",
        .components = &.{
            .{ .component_name = "Table Ordering", .subscriber_count = 1420, .severity = .partial_outage },
            .{ .component_name = "Kitchen KDS Sync", .subscriber_count = 890, .severity = .degraded_perf },
            .{ .component_name = "Menu & Allergens", .subscriber_count = 1150, .severity = .operational },
            .{ .component_name = "Gift Cards & Loyalty", .subscriber_count = 640, .severity = .operational },
        },
    });
}
```

## Reference

From [`src/widget/status_page_editor.zig`](../../src/widget/status_page_editor.zig).

```zig
pub const StatusPageEditor = struct {
    page_title: []const u8 = "Status Page Composer",
    subscriber_note: []const u8 = "Investigating elevated checkout latency.",
    components: []const StatusComponentRow = &.{},
    selected: usize = 0,
    publish_requested: bool = false,
    cycle_requested: ?usize = null,
    show_subscriber_note: bool = true,
    show_subscriber_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No public status components",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    degraded_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    outage_danger_style: Style = Style.default.withFg(.red).withBold(),
    note_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(s: PublicComponentHealth) []const u8;

    pub fn impactedCount(self: StatusPageEditor) usize;

    pub fn takePublish(self: *StatusPageEditor) bool;

    pub fn takeCycle(self: *StatusPageEditor) ?usize;

    pub fn handleKey(self: *StatusPageEditor, key: Key) bool;

    pub fn handleMouse(self: *StatusPageEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StatusPageEditor, area: Rect, buf: *Buffer) void;
};

pub const PublicComponentHealth = enum {
    operational,
    degraded_perf,
    partial_outage,
    major_outage,
};

pub const StatusComponentRow = struct {
    component_name: []const u8,
    subscriber_count: u32 = 0,
    severity: PublicComponentHealth = .operational,
};
```
