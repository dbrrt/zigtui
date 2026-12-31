# MilestoneCard

`MilestoneCard`: forge milestone summary showing due date, open/closed
issue counts, completion bar, and burndown delta.

![MilestoneCard](../screenshots/milestone_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMilestoneCard(s: *Stage) !void {
    try s.widget(zui.git.MilestoneCard{
        .title = "Autumn Tasting v2.0",
        .due_date = "2026-10-01",
        .closed_count = 18,
        .open_count = 6,
        .burndown_delta = 4,
        .issues = &.{
            .{ .number = 301, .title = "Finalize truffle jus reduction", .closed = true, .assignee = "auguste" },
            .{ .number = 305, .title = "Validate duck confit cure time", .closed = true, .assignee = "ferran" },
            .{ .number = 309, .title = "Calibrate pastry oven steam", .closed = false, .assignee = "marie" },
            .{ .number = 312, .title = "Publish sommelier pairing matrix", .closed = false, .assignee = "claire" },
        },
    });
}
```

## Reference

From [`src/widget/milestone_card.zig`](../../src/widget/milestone_card.zig).

```zig
pub const MilestoneCard = struct {
    title: []const u8 = "Milestone v1.0",
    due_date: []const u8 = "2026-05-01",
    open_count: u16 = 0,
    closed_count: u16 = 0,
    burndown_delta: i16 = 0,
    issues: []const MilestoneIssueRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_assignees: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    open_warning_style: Style = Style.default.withFg(.yellow),
    late_danger_style: Style = Style.default.withFg(.red).withBold(),
    due_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn completionPct(self: MilestoneCard) u8;

    pub fn takeOpen(self: *MilestoneCard) ?usize;

    pub fn handleKey(self: *MilestoneCard, key: Key) bool;

    pub fn handleMouse(self: *MilestoneCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MilestoneCard, area: Rect, buf: *Buffer) void;
};

pub const MilestoneIssueRow = struct {
    number: u32,
    title: []const u8,
    closed: bool = false,
    assignee: []const u8 = "",
};
```
