# HumanQueue

`HumanQueue`: escalated human-in-the-loop agent questions inbox prioritized
by blocking age, risk severity, and quick-reply choice chips.

![HumanQueue](../screenshots/human_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHumanQueue(s: *Stage) !void {
    try s.widget(zui.ai.HumanQueue{
        .title = "Chef Escalations",
        .selected = 0,
        .active_choice = 0,
        .questions = &.{
            .{ .agent = "buyer", .question = "Approve EUR 1,420 white truffle PO?", .age_sec = 95, .risk = .critical, .choices = &.{ "Approve", "Cap 800", "Reject" } },
            .{ .agent = "pastry", .question = "Swap Madagascar vanilla for Tahitian?", .age_sec = 32, .risk = .medium, .choices = &.{ "Yes", "Hold" } },
            .{ .agent = "host", .question = "Open patio table 14 for VIP walk-in?", .age_sec = 18, .risk = .low, .choices = &.{ "Seat", "Wait 15m" } },
        },
    });
}
```

## Reference

From [`src/widget/human_queue.zig`](../../src/widget/human_queue.zig).

```zig
pub const HumanQueue = struct {
    title: []const u8 = "Human Escalations",
    questions: []const HumanQuestion = &.{},
    selected: usize = 0,
    active_choice: usize = 0,
    pending_reply: ?HumanReply = null,
    show_header: bool = true,
    empty_text: []const u8 = "No escalated questions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    med_accent_style: Style = Style.default.withFg(.cyan),
    low_success_style: Style = Style.default.withFg(.green),
    choice_info_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeReply(self: *HumanQueue) ?HumanReply;

    pub fn criticalCount(self: HumanQueue) usize;

    pub fn handleKey(self: *HumanQueue, key: Key) bool;

    pub fn handleMouse(self: *HumanQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HumanQueue, area: Rect, buf: *Buffer) void;
};

pub const EscalationRisk = enum {
    low,
    medium,
    high,
    critical,
};

pub const HumanQuestion = struct {
    agent: []const u8,
    question: []const u8,
    age_sec: u32 = 0,
    risk: EscalationRisk = .medium,
    choices: []const []const u8 = &.{},
};

pub const HumanReply = struct {
    question_index: usize,
    choice_index: usize,
};
```
