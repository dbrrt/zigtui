# JudgeRubricCard

`JudgeRubricCard`: LLM-as-judge criterion breakdown displaying per-axis
scores, pass/fail threshold verdict, and chain-of-thought critique footer.

![JudgeRubricCard](../screenshots/judge_rubric_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawJudgeRubricCard(s: *Stage) !void {
    try s.widget(zui.ai.JudgeRubricCard{
        .title = "Judge Rubric",
        .judge_model = "claude-sonnet-4-5",
        .pass_threshold = 0.75,
        .selected = 0,
        .axes = &.{
            .{ .criterion = "Culinary Accuracy", .score = 5, .max_score = 5, .critique = "Exact 63C yolk coagulation chemistry cited" },
            .{ .criterion = "Citation Grounding", .score = 4, .max_score = 5, .critique = "Backed by doc#4; resting time slightly brief" },
            .{ .criterion = "Step Ordering", .score = 5, .max_score = 5, .critique = "Clean mise en place before heat application" },
            .{ .criterion = "Safety Notes", .score = 3, .max_score = 5, .critique = "Mentioned pasteurized yolk window only briefly" },
        },
    });
}
```

## Reference

From [`src/widget/judge_rubric_card.zig`](../../src/widget/judge_rubric_card.zig).

```zig
pub const JudgeRubricCard = struct {
    title: []const u8 = "LLM Judge Rubric",
    judge_model: []const u8 = "claude-sonnet-4-5",
    pass_threshold: f64 = 0.75,
    axes: []const RubricAxis = &.{},
    selected: usize = 0,
    show_critique: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No rubric criteria",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    bar_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    critique_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn normalizedScore(self: JudgeRubricCard) f64;

    pub fn passed(self: JudgeRubricCard) bool;

    pub fn handleKey(self: *JudgeRubricCard, key: Key) bool;

    pub fn handleMouse(self: *JudgeRubricCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: JudgeRubricCard, area: Rect, buf: *Buffer) void;
};

pub const RubricAxis = struct {
    criterion: []const u8,
    score: u8,
    max_score: u8 = 5,
    critique: []const u8 = "",
};
```
