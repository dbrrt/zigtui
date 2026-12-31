# RegressionDiff

`RegressionDiff`: evaluation-run comparison table surfacing newly failing
regressions, fixed test cases, score deltas, and turn latency shifts.

![RegressionDiff](../screenshots/regression_diff.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRegressionDiff(s: *Stage) !void {
    try s.widget(zui.ai.RegressionDiff{
        .title = "Eval Regression",
        .baseline_tag = "v1.4",
        .candidate_tag = "v1.5",
        .selected = 0,
        .cases = &.{
            .{ .name = "allergen_shellfish_flag", .base_score = 0.96, .cand_score = 0.58, .base_ms = 410, .cand_ms = 530, .base_pass = true, .cand_pass = false },
            .{ .name = "sourdough_hydration_math", .base_score = 0.62, .cand_score = 0.94, .base_ms = 390, .cand_ms = 310, .base_pass = false, .cand_pass = true },
            .{ .name = "confit_cure_ratio", .base_score = 0.91, .cand_score = 0.93, .base_ms = 280, .cand_ms = 275, .base_pass = true, .cand_pass = true },
            .{ .name = "custard_curdle_temp", .base_score = 0.88, .cand_score = 0.92, .base_ms = 320, .cand_ms = 290, .base_pass = true, .cand_pass = true },
        },
    });
}
```

## Reference

From [`src/widget/regression_diff.zig`](../../src/widget/regression_diff.zig).

```zig
pub const RegressionDiff = struct {
    title: []const u8 = "Eval Regression Diff",
    baseline_tag: []const u8 = "v1.4",
    candidate_tag: []const u8 = "v1.5",
    cases: []const RegressionCase = &.{},
    selected: usize = 0,
    show_latency: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No eval comparison cases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    gain_success_style: Style = Style.default.withFg(.green).withBold(),
    reg_danger_style: Style = Style.default.withFg(.red).withBold(),
    neutral_info_style: Style = Style.default.withFg(.cyan),
    latency_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn regressionCount(self: RegressionDiff) usize;

    pub fn improvementCount(self: RegressionDiff) usize;

    pub fn handleKey(self: *RegressionDiff, key: Key) bool;

    pub fn handleMouse(self: *RegressionDiff, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RegressionDiff, area: Rect, buf: *Buffer) void;
};

pub const RegressionCase = struct {
    name: []const u8,
    base_score: f64 = 0.0,
    cand_score: f64 = 0.0,
    base_ms: u32 = 0,
    cand_ms: u32 = 0,
    base_pass: bool = true,
    cand_pass: bool = true,
};
```
