# ProblemSummary

`ProblemSummary`: folder or file error, warning, and hint counts with
severity filter toggles.

![ProblemSummary](../screenshots/problem_summary.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProblemSummary(s: *Stage) !void {
    try s.widget(zui.code.ProblemSummary{
        .selected = 0,
        .entries = &.{
            .{ .path = "src/order.zig", .errors = 3, .warnings = 1, .hints = 2 },
            .{ .path = "src/receipt.zig", .errors = 1, .warnings = 4, .hints = 0 },
            .{ .path = "src/menu.zig", .errors = 0, .warnings = 2, .hints = 5 },
            .{ .path = "src/pantry.zig", .errors = 0, .warnings = 0, .hints = 3 },
        },
    });
}
```

## Reference

From [`src/widget/problem_summary.zig`](../../src/widget/problem_summary.zig).

```zig
pub const ProblemSummary = struct {
    entries: []const ProblemEntry = &.{},
    only_errors: bool = false,
    show_hints: bool = true,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No problems",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    info_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Underlying `entries` index chosen with Enter or double-click, once.
    pub fn takePicked(self: *ProblemSummary) ?usize;

    /// `e` toggles `only_errors`, `i` toggles `show_hints`, and Enter picks a path.
    pub fn handleKey(self: *ProblemSummary, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ProblemSummary, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProblemSummary, area: Rect, buf: *Buffer) void;
};

pub const ProblemEntry = struct {
    path: []const u8,
    errors: u32 = 0,
    warnings: u32 = 0,
    hints: u32 = 0,
};
```
