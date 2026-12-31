# ResponderRoster

`ResponderRoster`: active incident war-room roles card (`Commander`,
`Comms`, `Ops Lead`, `Scribe`) with paging ack state and handoff countdown.

![ResponderRoster](../screenshots/responder_roster.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawResponderRoster(s: *Stage) !void {
    try s.widget(zui.ops.ResponderRoster{
        .incident_id = "INC-402 War-Room",
        .roles = &.{
            .{ .role_title = "Commander", .responder_handle = "camille", .handoff_in = "1h45m", .state = .active },
            .{ .role_title = "Ops Lead", .responder_handle = "kenji", .handoff_in = "20m", .state = .handoff_due },
            .{ .role_title = "Comms", .responder_handle = "sara", .handoff_in = "2h10m", .state = .acked },
            .{ .role_title = "DB Scribe", .responder_handle = "mateo", .handoff_in = "3h00m", .state = .paged },
        },
    });
}
```

## Reference

From [`src/widget/responder_roster.zig`](../../src/widget/responder_roster.zig).

```zig
pub const ResponderRoster = struct {
    incident_id: []const u8 = "INC-402 Responders",
    roles: []const ResponderRoleRow = &.{},
    selected: usize = 0,
    page_requested: ?usize = null,
    show_handoff_timers: bool = true,
    show_ack_badges: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No incident roles assigned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    handoff_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    paged_danger_style: Style = Style.default.withFg(.red).withBold(),
    acked_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn ackBadge(s: PagingAckState) []const u8;

    pub fn unackedCount(self: ResponderRoster) usize;

    pub fn takePage(self: *ResponderRoster) ?usize;

    pub fn handleKey(self: *ResponderRoster, key: Key) bool;

    pub fn handleMouse(self: *ResponderRoster, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ResponderRoster, area: Rect, buf: *Buffer) void;
};

pub const PagingAckState = enum {
    active,
    paged,
    acked,
    handoff_due,
};

pub const ResponderRoleRow = struct {
    role_title: []const u8,
    responder_handle: []const u8,
    handoff_in: []const u8 = "2h15m",
    state: PagingAckState = .active,
};
```
