# HandoffCard

`HandoffCard`: agent delegation summary card showing source and target
agents, handoff state, passed context items, and returned answer.

![HandoffCard](../screenshots/handoff_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHandoffCard(s: *Stage) !void {
    try s.widget(zui.ai.HandoffCard{
        .from_agent = "maitre-d",
        .to_agent = "sommelier",
        .state = .done,
        .duration_ms = 1_350,
        .task = "pair 3 pours for mushroom tasting",
        .context = &.{ "table 7, nut-free", "budget <= $48/guest" },
        .answer = "Junmai Daiginjo -> Savagnin -> Hojicha",
    });
}
```

## Reference

From [`src/widget/handoff_card.zig`](../../src/widget/handoff_card.zig).

```zig
pub const HandoffCard = struct {
    from_agent: []const u8 = "orchestrator",
    to_agent: []const u8 = "worker",
    task: []const u8 = "",
    context: []const []const u8 = &.{},
    answer: []const u8 = "",
    state: HandoffState = .active,
    duration_ms: u64 = 0,
    show_context: bool = true,
    show_answer: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: HandoffCard, area: Rect, buf: *Buffer) void;
};

pub const HandoffState = enum { pending, active, done, failed };
```
