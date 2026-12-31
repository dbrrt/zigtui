# SessionAuditList

`SessionAuditList`: interactive bastion/kubectl/psql sessions table with
user, target host, command count, duration, recording flag, and terminate key.

![SessionAuditList](../screenshots/session_audit_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSessionAuditList(s: *Stage) !void {
    try s.widget(zui.ops.SessionAuditList{
        .title = "Bastion Audit: bistro",
        .sessions = &.{
            .{ .user = "kenji", .target_host = "pg-recipes-0", .protocol = "psql", .command_count = 14, .duration_label = "18m", .privileged = true },
            .{ .user = "mateo", .target_host = "order-api-7f9", .protocol = "k8s", .command_count = 5, .duration_label = "7m", .privileged = false },
            .{ .user = "sara", .target_host = "bastion-eu-01", .protocol = "ssh", .command_count = 22, .duration_label = "34m", .privileged = false },
            .{ .user = "camille", .target_host = "oven-gw-n04", .protocol = "ssh", .command_count = 9, .duration_label = "12m", .privileged = true },
        },
    });
}
```

## Reference

From [`src/widget/session_audit_list.zig`](../../src/widget/session_audit_list.zig).

```zig
pub const SessionAuditList = struct {
    title: []const u8 = "Live Bastion & Kubectl Sessions",
    sessions: []const AuditSessionRow = &.{},
    selected: usize = 0,
    terminate_requested: ?usize = null,
    show_command_counts: bool = true,
    show_protocols: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active interactive sessions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green),
    priv_danger_style: Style = Style.default.withFg(.red).withBold(),
    proto_info_style: Style = Style.default.withFg(.cyan),
    cmd_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn privilegedCount(self: SessionAuditList) usize;

    pub fn takeTerminate(self: *SessionAuditList) ?usize;

    pub fn handleKey(self: *SessionAuditList, key: Key) bool;

    pub fn handleMouse(self: *SessionAuditList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SessionAuditList, area: Rect, buf: *Buffer) void;
};

pub const AuditSessionRow = struct {
    user: []const u8,
    target_host: []const u8,
    protocol: []const u8 = "ssh",
    command_count: u16 = 4,
    duration_label: []const u8 = "11m",
    privileged: bool = false,
};
```
