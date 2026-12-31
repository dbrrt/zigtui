# PostmortemActions

`PostmortemActions`: follow-up remediation tracker classifying `prevent`,
`detect`, and `mitigate` action items with owner and SLA due date.

![PostmortemActions](../screenshots/postmortem_actions.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPostmortemActions(s: *Stage) !void {
    try s.widget(zui.ops.PostmortemActions{
        .review_title = "PIR-402 Follow-Ups",
        .items = &.{
            .{ .ticket_id = "SRE-91", .title = "Cap PG pool per pod", .owner = "kenji", .sla_due = "-2d", .category = .prevent, .status = .overdue },
            .{ .ticket_id = "SRE-94", .title = "Alert queue > 80ms", .owner = "sara", .sla_due = "5d", .category = .detect, .status = .in_progress },
            .{ .ticket_id = "SRE-96", .title = "One-key read replica", .owner = "mateo", .sla_due = "14d", .category = .mitigate, .status = .open },
            .{ .ticket_id = "SRE-88", .title = "Load-test dinner rush", .owner = "camille", .sla_due = "done", .category = .prevent, .status = .done },
        },
    });
}
```

## Reference

From [`src/widget/postmortem_actions.zig`](../../src/widget/postmortem_actions.zig).

```zig
pub const PostmortemActions = struct {
    review_title: []const u8 = "Postmortem Follow-Ups",
    items: []const PostmortemActionRow = &.{},
    selected: usize = 0,
    open_ticket_requested: ?usize = null,
    show_owners: bool = true,
    show_sla_dates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No postmortem action items",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    prog_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    overdue_danger_style: Style = Style.default.withFg(.red).withBold(),
    cat_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn classTag(c: RemediationClass) []const u8;

    pub fn statusTag(s: ActionItemStatus) []const u8;

    pub fn overdueCount(self: PostmortemActions) usize;

    pub fn takeOpenTicket(self: *PostmortemActions) ?usize;

    pub fn handleKey(self: *PostmortemActions, key: Key) bool;

    pub fn handleMouse(self: *PostmortemActions, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PostmortemActions, area: Rect, buf: *Buffer) void;
};

pub const RemediationClass = enum {
    prevent,
    detect,
    mitigate,
};

pub const ActionItemStatus = enum {
    open,
    in_progress,
    overdue,
    done,
};

pub const PostmortemActionRow = struct {
    ticket_id: []const u8,
    title: []const u8,
    owner: []const u8 = "sre",
    sla_due: []const u8 = "7d",
    category: RemediationClass = .prevent,
    status: ActionItemStatus = .open,
};
```
