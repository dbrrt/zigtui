# VectorCollectionList

`VectorCollectionList`: vector database namespace / collection table showing
vector counts, dimensions, distance metric (`cosine`/`dot`/`L2`),
quantization precision, and resident RAM footprint.

![VectorCollectionList](../screenshots/vector_collection_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVectorCollectionList(s: *Stage) !void {
    try s.widget(zui.ai.VectorCollectionList{
        .title = "Vector Collections",
        .selected = 0,
        .collections = &.{
            .{ .name = "recipes_dense", .vectors = 42_000, .dimensions = 1024, .metric = .cosine, .quantization = "FP16", .ram_mb = 98 },
            .{ .name = "wine_notes", .vectors = 18_500, .dimensions = 768, .metric = .dot, .quantization = "INT8", .ram_mb = 21 },
            .{ .name = "pantry_skus", .vectors = 6_400, .dimensions = 384, .metric = .l2, .quantization = "PQ8", .ram_mb = 5 },
            .{ .name = "menu_archive", .vectors = 12_100, .dimensions = 1024, .metric = .cosine, .quantization = "FP16", .ram_mb = 29 },
        },
    });
}
```

## Reference

From [`src/widget/vector_collection_list.zig`](../../src/widget/vector_collection_list.zig).

```zig
pub const VectorCollectionList = struct {
    title: []const u8 = "Vector Collections",
    collections: []const VectorCollection = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No vector collections",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    metric_info_style: Style = Style.default.withFg(.cyan),
    quant_accent_style: Style = Style.default.withFg(.magenta),
    ram_warning_style: Style = Style.default.withFg(.yellow),
    ok_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalVectors(self: VectorCollectionList) u64;

    pub fn totalRamMb(self: VectorCollectionList) u64;

    pub fn metricName(m: DistanceMetric) []const u8;

    pub fn handleKey(self: *VectorCollectionList, key: Key) bool;

    pub fn handleMouse(self: *VectorCollectionList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VectorCollectionList, area: Rect, buf: *Buffer) void;
};

pub const DistanceMetric = enum {
    cosine,
    dot,
    l2,
};

pub const VectorCollection = struct {
    name: []const u8,
    vectors: u32,
    dimensions: u16 = 1024,
    metric: DistanceMetric = .cosine,
    quantization: []const u8 = "FP16",
    ram_mb: u32 = 0,
};
```
