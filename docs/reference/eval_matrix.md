# EvalMatrix

`EvalMatrix`: a prompt-by-model evaluation grid with pass rates, scores
and an inline preview of the selected cell's output.

![EvalMatrix](../screenshots/eval_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEvalMatrix(s: *Stage) !void {
    try s.widget(zui.ai.EvalMatrix{
        .focused = true,
        .models = &.{ "sonnet", "mini", "local" },
        .cases = &.{
            .{ .name = "late_order", .results = &.{
                .{ .passed = true, .score = 98, .output = "Table 9 held on unpaid status" },
                .{ .passed = true, .score = 91, .output = "Waiting on payment callback" },
                .{ .passed = false, .score = 45, .output = "No late tables found" },
            } },
            .{ .name = "allergen", .results = &.{
                .{ .passed = true, .score = 96, .output = "Flags sesame and soy" },
                .{ .passed = false, .score = 62, .output = "Missed sesame oil" },
                .{ .passed = true, .score = 88, .output = "Sesame + soy broth" },
            } },
            .{ .name = "split_bill", .results = &.{
                .{ .passed = true, .score = 100, .output = "3 × $14.00 exact" },
                .{ .passed = true, .score = 95, .output = "3 × $14.00" },
                .{ .passed = true, .score = 90, .output = "$14 each" },
            } },
        },
    });
}
```

## Reference

From [`src/widget/eval_matrix.zig`](../../src/widget/eval_matrix.zig).

```zig
pub const EvalMatrix = struct {
    models: []const []const u8 = &.{},
    cases: []const EvalCase = &.{},
    row: usize = 0,
    col: usize = 0,
    offset: usize = 0,
    show_preview: bool = true,
    focused: bool = false,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_style: Style = Style.default.withFg(.green),
    fail_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Number of passing cases for model column `model_index`.
    pub fn passCount(self: EvalMatrix, model_index: usize) usize;

    /// Arrow keys navigate across cases and model columns; Home/End/Page keys
    /// jump vertically.
    pub fn handleKey(self: *EvalMatrix, key: Key, area: Rect) bool;

    /// Clicking a cell selects its case and model; the wheel scrolls cases.
    pub fn handleMouse(self: *EvalMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EvalMatrix, area: Rect, buf: *Buffer) void;
};

pub const EvalCell = struct {
    passed: bool = true,
    /// Optional 0–100 score percentage.
    score: ?u8 = null,
    latency_ms: ?u64 = null,
    output: []const u8 = "",
};

pub const EvalCase = struct {
    name: []const u8,
    /// One entry per column in `EvalMatrix.models`.
    results: []const EvalCell = &.{},
};
```
