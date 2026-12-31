# ClusterEventStream

`ClusterEventStream`: deduplicated orchestrator warning/normal events table
with occurrence count, first/last seen window, and object reference.

![ClusterEventStream](../screenshots/cluster_event_stream.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawClusterEventStream(s: *Stage) !void {
    try s.widget(zui.ops.ClusterEventStream{
        .stream_title = "Events: kitchen-prod",
        .burst_threshold = 10,
        .events = &.{
            .{ .reason = "BackOff", .object_ref = "pod/oven-bridge-4", .message = "crashloop", .occurrences = 14, .first_seen = "9m", .last_seen = "4s", .severity = .warning },
            .{ .reason = "Unhealthy", .object_ref = "pod/ticket-7d4b-1", .message = "probe 503", .occurrences = 3, .first_seen = "2m", .last_seen = "18s", .severity = .warning },
            .{ .reason = "ScaledUp", .object_ref = "hpa/dinner-rush", .message = "5->9 pods", .occurrences = 1, .first_seen = "1m", .last_seen = "1m", .severity = .normal },
            .{ .reason = "Pulled", .object_ref = "pod/menu-api-9c", .message = "v2.4.1", .occurrences = 4, .first_seen = "5m", .last_seen = "40s", .severity = .normal },
        },
    });
}
```

## Reference

From [`src/widget/cluster_event_stream.zig`](../../src/widget/cluster_event_stream.zig).

```zig
pub const ClusterEventStream = struct {
    stream_title: []const u8 = "Cluster Events",
    burst_threshold: u32 = 10,
    events: []const ClusterEventRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_counts: bool = true,
    show_timestamps: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cluster events recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    burst_danger_style: Style = Style.default.withFg(.red).withBold(),
    obj_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn warningCount(self: ClusterEventStream) usize;

    pub fn takeInspect(self: *ClusterEventStream) ?usize;

    pub fn handleKey(self: *ClusterEventStream, key: Key) bool;

    pub fn handleMouse(self: *ClusterEventStream, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ClusterEventStream, area: Rect, buf: *Buffer) void;
};

pub const ClusterEventSeverity = enum {
    normal,
    warning,
};

pub const ClusterEventRow = struct {
    reason: []const u8,
    object_ref: []const u8,
    message: []const u8 = "",
    occurrences: u32 = 1,
    first_seen: []const u8 = "10m",
    last_seen: []const u8 = "12s",
    severity: ClusterEventSeverity = .normal,
};
```
