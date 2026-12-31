# DocIngestionQueue

`DocIngestionQueue`: corpus indexing pipeline table tracking `parse`,
`chunk`, `embed`, and `upsert` stages per document with retry requests.

![DocIngestionQueue](../screenshots/doc_ingestion_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDocIngestionQueue(s: *Stage) !void {
    try s.widget(zui.ai.DocIngestionQueue{
        .title = "Ingestion Pipeline",
        .selected = 1,
        .docs = &.{
            .{ .name = "escoffier_sauces.pdf", .stage = .done, .chunks = 148, .progress_pct = 100 },
            .{ .name = "sourdough_ferment.md", .stage = .embed, .chunks = 64, .progress_pct = 72 },
            .{ .name = "pastry_ratios.jsonl", .stage = .chunk, .chunks = 31, .progress_pct = 38 },
            .{ .name = "cellar_stock.csv", .stage = .failed, .chunks = 12, .progress_pct = 19 },
        },
    });
}
```

## Reference

From [`src/widget/doc_ingestion_queue.zig`](../../src/widget/doc_ingestion_queue.zig).

```zig
pub const DocIngestionQueue = struct {
    title: []const u8 = "Ingestion Pipeline",
    docs: []const IngestionDoc = &.{},
    selected: usize = 0,
    retry_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No documents in ingestion queue",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    queued_muted_style: Style = Style.default.withDim(),
    stage_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn completedCount(self: DocIngestionQueue) usize;

    pub fn failedCount(self: DocIngestionQueue) usize;

    pub fn takeRetry(self: *DocIngestionQueue) ?usize;

    pub fn stageBadges(stage: IngestionStage) []const u8;

    pub fn handleKey(self: *DocIngestionQueue, key: Key) bool;

    pub fn handleMouse(self: *DocIngestionQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DocIngestionQueue, area: Rect, buf: *Buffer) void;
};

pub const IngestionStage = enum {
    queued,
    parse,
    chunk,
    embed,
    upsert,
    done,
    failed,
};

pub const IngestionDoc = struct {
    name: []const u8,
    stage: IngestionStage = .queued,
    chunks: u16 = 0,
    progress_pct: u8 = 0,
};
```
