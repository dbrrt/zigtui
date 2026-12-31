# IndexStatusCard

`IndexStatusCard`: vector-embedding index summary displaying document and
vector counts, embedding dimensionality, HNSW graph build bar, and staleness.

![IndexStatusCard](../screenshots/index_status_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIndexStatusCard(s: *Stage) !void {
    try s.widget(zui.ai.IndexStatusCard{
        .title = "Vector Index",
        .index_name = "cookbook_hnsw",
        .model_name = "bge-m3",
        .doc_count = 4_820,
        .vector_count = 28_940,
        .dimensions = 1024,
        .hnsw_progress = 0.92,
        .stale_minutes = 3,
        .state = .ready,
        .selected_metric = 0,
    });
}
```

## Reference

From [`src/widget/index_status_card.zig`](../../src/widget/index_status_card.zig).

```zig
pub const IndexStatusCard = struct {
    title: []const u8 = "Vector Index",
    index_name: []const u8 = "corpus_v1",
    model_name: []const u8 = "embed-3-large",
    doc_count: u32 = 0,
    vector_count: u32 = 0,
    dimensions: u16 = 1536,
    hnsw_progress: f64 = 1.0,
    stale_minutes: u32 = 0,
    state: IndexBuildState = .ready,
    selected_metric: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    build_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    stale_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: IndexBuildState) []const u8;

    pub fn handleKey(self: *IndexStatusCard, key: Key) bool;

    pub fn handleMouse(self: *IndexStatusCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IndexStatusCard, area: Rect, buf: *Buffer) void;
};

pub const IndexBuildState = enum {
    ready,
    building,
    stale,
    error_state,
};
```
