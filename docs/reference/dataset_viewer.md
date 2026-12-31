# DatasetViewer

`DatasetViewer`: paginated prompt, model output, reference answer, and
evaluation score table for LLM eval suites and fine-tuning datasets.

![DatasetViewer](../screenshots/dataset_viewer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDatasetViewer(s: *Stage) !void {
    try s.widget(zui.ai.DatasetViewer{
        .title = "Culinary QA Eval",
        .page_size = 3,
        .selected = 0,
        .entries = &.{
            .{ .id = "#01", .prompt = "Med-rare ribeye temp?", .output = "54C core", .reference = "54C (130F)", .score = 0.96 },
            .{ .id = "#02", .prompt = "72% dough water/1kg?", .output = "720g H2O", .reference = "720g per 1kg flour", .score = 0.94 },
            .{ .id = "#03", .prompt = "Buttermilk substitute?", .output = "heavy cream", .reference = "milk + lemon", .score = 0.38 },
            .{ .id = "#04", .prompt = "Roux ratio by weight?", .output = "1:1 fat/flour", .reference = "1:1 butter:flour", .score = 0.92 },
        },
    });
}
```

## Reference

From [`src/widget/dataset_viewer.zig`](../../src/widget/dataset_viewer.zig).

```zig
pub const DatasetViewer = struct {
    title: []const u8 = "Eval Dataset",
    entries: []const DatasetRow = &.{},
    page_size: usize = 3,
    selected: usize = 0,
    pass_threshold: f64 = 0.8,
    show_header: bool = true,
    empty_text: []const u8 = "No dataset rows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    prompt_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn effectivePageSize(self: DatasetViewer) usize;

    pub fn pageCount(self: DatasetViewer) usize;

    pub fn currentPage(self: DatasetViewer) usize;

    pub fn meanScore(self: DatasetViewer) f64;

    pub fn handleKey(self: *DatasetViewer, key: Key) bool;

    pub fn handleMouse(self: *DatasetViewer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DatasetViewer, area: Rect, buf: *Buffer) void;
};

pub const DatasetRow = struct {
    id: []const u8,
    prompt: []const u8,
    output: []const u8,
    reference: []const u8 = "",
    score: f64 = 0,
};
```
