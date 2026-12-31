# AccessRequestQueue

`AccessRequestQueue`: just-in-time privilege elevation inbox showing
requester, target role, TTL duration, ticket link, and approve/deny actions.

![AccessRequestQueue](../screenshots/access_request_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAccessRequestQueue(s: *Stage) !void {
    try s.widget(zui.ops.AccessRequestQueue{
        .inbox_title = "JIT Access: bistro",
        .requests = &.{
            .{ .requester = "kenji", .target_role = "rds-recipes-rw", .ttl_label = "45m", .ticket_ref = "INC-402", .verdict = .pending },
            .{ .requester = "mateo", .target_role = "eks-prod-exec", .ttl_label = "30m", .ticket_ref = "INC-402", .verdict = .pending },
            .{ .requester = "sara", .target_role = "vault-pos-rot", .ttl_label = "1h", .ticket_ref = "OPS-21", .verdict = .approved },
            .{ .requester = "guest", .target_role = "s3-billing-adm", .ttl_label = "4h", .ticket_ref = "REQ-9", .verdict = .denied },
        },
    });
}
```

## Reference

From [`src/widget/access_request_queue.zig`](../../src/widget/access_request_queue.zig).

```zig
pub const AccessRequestQueue = struct {
    inbox_title: []const u8 = "JIT Access Inbox",
    requests: []const AccessRequestRow = &.{},
    selected: usize = 0,
    decision_requested: ?AccessDecisionEvent = null,
    show_tickets: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No pending access requests",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    approved_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    denied_danger_style: Style = Style.default.withFg(.red).withBold(),
    role_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pendingCount(self: AccessRequestQueue) usize;

    pub fn takeDecision(self: *AccessRequestQueue) ?AccessDecisionEvent;

    pub fn handleKey(self: *AccessRequestQueue, key: Key) bool;

    pub fn handleMouse(self: *AccessRequestQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AccessRequestQueue, area: Rect, buf: *Buffer) void;
};

pub const AccessVerdict = enum {
    pending,
    approved,
    denied,
};

pub const AccessDecisionEvent = struct {
    index: usize,
    approved: bool,
};

pub const AccessRequestRow = struct {
    requester: []const u8,
    target_role: []const u8,
    ttl_label: []const u8 = "1h",
    ticket_ref: []const u8 = "INC-1",
    verdict: AccessVerdict = .pending,
};
```
