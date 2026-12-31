# NotebookCell

`NotebookCell`: executable literate-code cell pairing source lines,
execution counter, elapsed latency pill, and rich evaluation output lines.

![NotebookCell](../screenshots/notebook_cell.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNotebookCell(s: *Stage) !void {
    try s.widget(zui.code.NotebookCell{
        .exec_count = 7,
        .language = "zig",
        .state = .done,
        .elapsed_ms = 19,
        .source_lines = &.{
            "const stock = reduce(1200, 0.45);",
            "stock.brix()",
        },
        .output_lines = &.{
            "14.8 Brix (demi-glace glaze)",
        },
    });
}
```

## Reference

From [`src/widget/notebook_cell.zig`](../../src/widget/notebook_cell.zig).

```zig
pub const NotebookCell = struct {
    exec_count: u32 = 1,
    language: []const u8 = "zig",
    state: CellRunState = .done,
    elapsed_ms: u32 = 0,
    source_lines: []const []const u8 = &.{},
    output_lines: []const []const u8 = &.{},
    run_requested: bool = false,
    show_output: bool = true,
    borders: BorderSet = .rounded,
    empty_text: []const u8 = "Empty notebook cell",
    focused: bool = true,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    title_style: Style = Style.default.withBold(),
    count_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    code_info_style: Style = Style.default.withFg(.cyan),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    run_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeRun(self: *NotebookCell) bool;

    pub fn stateLabel(st: CellRunState) []const u8;

    pub fn handleKey(self: *NotebookCell, key: Key) bool;

    pub fn handleMouse(self: *NotebookCell, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NotebookCell, area: Rect, buf: *Buffer) void;
};

pub const CellRunState = enum {
    idle,
    queued,
    running,
    done,
    failed,
};
```
