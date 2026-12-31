# IncidentTimeline

`IncidentTimeline`: multi-source war-room timeline interleaving alerts,
deployments, chat pins, public status updates, and mitigations.

![IncidentTimeline](../screenshots/incident_timeline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIncidentTimeline(s: *Stage) !void {
    try s.widget(zui.ops.IncidentTimeline{
        .incident_title = "INC-402 Dinner Rush 5xx",
        .events = &.{
            .{ .timestamp = "19:01", .source = .deploy, .actor = "ci", .summary = "order-api v2.9.0 rollout" },
            .{ .timestamp = "19:03", .source = .alert, .actor = "pager", .summary = "checkout 5xx > 14%" },
            .{ .timestamp = "19:05", .source = .chat_pin, .actor = "camille", .summary = "pg pool saturated" },
            .{ .timestamp = "19:07", .source = .status_page, .actor = "sara", .summary = "posted degraded orders" },
            .{ .timestamp = "19:11", .source = .mitigation, .actor = "kenji", .summary = "rolled back v2.8.4" },
        },
    });
}
```

## Reference

From [`src/widget/incident_timeline.zig`](../../src/widget/incident_timeline.zig).

```zig
pub const IncidentTimeline = struct {
    incident_title: []const u8 = "INC-402 War-Room Timeline",
    events: []const WarRoomEventRow = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_timestamps: bool = true,
    show_actors: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No incident events recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    mitigation_success_style: Style = Style.default.withFg(.green).withBold(),
    deploy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    alert_danger_style: Style = Style.default.withFg(.red).withBold(),
    comms_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn sourceBadge(s: WarRoomEventSource) []const u8;

    pub fn mitigationCount(self: IncidentTimeline) usize;

    pub fn takePin(self: *IncidentTimeline) ?usize;

    pub fn handleKey(self: *IncidentTimeline, key: Key) bool;

    pub fn handleMouse(self: *IncidentTimeline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IncidentTimeline, area: Rect, buf: *Buffer) void;
};

pub const WarRoomEventSource = enum {
    alert,
    deploy,
    chat_pin,
    status_page,
    mitigation,
};

pub const WarRoomEventRow = struct {
    timestamp: []const u8,
    source: WarRoomEventSource = .alert,
    actor: []const u8 = "pager",
    summary: []const u8,
};
```
