# CodeMetricsCard

`CodeMetricsCard`: language breakdown card tallying code, comment, and blank
lines alongside file count, composition bar, and churn sparkline.

![CodeMetricsCard](../screenshots/code_metrics_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCodeMetricsCard(s: *Stage) !void {
    try s.widget(zui.code.CodeMetricsCard{
        .title = "Codebase Metrics",
        .selected = 0,
        .languages = &.{
            .{ .language = "Zig", .files = 142, .code_lines = 28400, .comment_lines = 4200, .blank_lines = 3100, .churn_samples = &.{ 3, 5, 8, 6, 9, 7 } },
            .{ .language = "Python", .files = 6, .code_lines = 840, .comment_lines = 120, .blank_lines = 110, .churn_samples = &.{ 1, 2, 1, 3, 2, 1 } },
            .{ .language = "SQL", .files = 11, .code_lines = 1620, .comment_lines = 290, .blank_lines = 240, .churn_samples = &.{ 2, 2, 5, 4, 3, 4 } },
            .{ .language = "Markdown", .files = 18, .code_lines = 2100, .comment_lines = 0, .blank_lines = 420, .churn_samples = &.{ 2, 4, 6, 5, 4, 8 } },
        },
    });
}
```

## Reference

From [`src/widget/code_metrics_card.zig`](../../src/widget/code_metrics_card.zig).

```zig
pub const CodeMetricsCard = struct {
    title: []const u8 = "Codebase Metrics",
    languages: []const LangMetrics = &.{},
    selected: usize = 0,
    show_churn: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No source metrics collected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lang_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    code_success_style: Style = Style.default.withFg(.green),
    comment_info_style: Style = Style.default.withFg(.cyan),
    churn_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCodeLines(self: CodeMetricsCard) u64;

    pub fn totalFiles(self: CodeMetricsCard) u32;

    pub fn handleKey(self: *CodeMetricsCard, key: Key) bool;

    pub fn handleMouse(self: *CodeMetricsCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CodeMetricsCard, area: Rect, buf: *Buffer) void;
};

pub const LangMetrics = struct {
    language: []const u8,
    files: u16 = 0,
    code_lines: u32 = 0,
    comment_lines: u32 = 0,
    blank_lines: u32 = 0,
    churn_samples: []const u16 = &.{},
};
```
