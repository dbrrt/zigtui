# NotebookOutline

`NotebookOutline`: literate notebook section and cell navigator displaying
execution order, dirty-output flags, kernel status, and run-below action.

![NotebookOutline](../screenshots/notebook_outline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNotebookOutline(s: *Stage) !void {
    try s.widget(zui.code.NotebookOutline{
        .title = "Notebook Outline",
        .kernel = .idle,
        .selected = 1,
        .cells = &.{
            .{ .heading = "# Sauce Reduction Study", .is_markdown = true },
            .{ .heading = "loadBrixSamples()", .exec_order = 1 },
            .{ .heading = "fitReductionCurve()", .exec_order = 2, .dirty = true },
            .{ .heading = "plotViscosity()", .exec_order = 3 },
        },
    });
}
```

## Reference

From [`src/widget/notebook_outline.zig`](../../src/widget/notebook_outline.zig).

```zig
pub const NotebookOutline = struct {
    title: []const u8 = "Notebook Outline",
    kernel: KernelState = .idle,
    cells: []const OutlineCellEntry = &.{},
    selected: usize = 0,
    run_below_requested: ?usize = null,
    show_order: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Notebook has no cells",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    idle_success_style: Style = Style.default.withFg(.green).withBold(),
    busy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    dead_danger_style: Style = Style.default.withFg(.red).withBold(),
    md_accent_style: Style = Style.default.withFg(.magenta),
    code_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn dirtyCount(self: NotebookOutline) usize;

    pub fn takeRunBelow(self: *NotebookOutline) ?usize;

    pub fn kernelBadge(k: KernelState) []const u8;

    pub fn handleKey(self: *NotebookOutline, key: Key) bool;

    pub fn handleMouse(self: *NotebookOutline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NotebookOutline, area: Rect, buf: *Buffer) void;
};

pub const KernelState = enum {
    idle,
    busy,
    disconnected,
};

pub const OutlineCellEntry = struct {
    heading: []const u8,
    is_markdown: bool = false,
    exec_order: u16 = 0,
    dirty: bool = false,
};
```
