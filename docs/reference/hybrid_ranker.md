# HybridRanker

`HybridRanker`: side-by-side BM25 lexical vs dense vector Reciprocal Rank
Fusion (`RRF`) breakdown with tunable lexical/vector fusion weight.

![HybridRanker](../screenshots/hybrid_ranker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHybridRanker(s: *Stage) !void {
    try s.widget(zui.ai.HybridRanker{
        .title = "Hybrid RRF Fusion",
        .lexical_weight = 0.4,
        .rrf_k = 60,
        .selected = 0,
        .candidates = &.{
            .{ .doc_id = "d12", .title = "Saffron Bouillabaisse", .bm25_rank = 1, .vector_rank = 2 },
            .{ .doc_id = "d04", .title = "Marseille Fish Fumets", .bm25_rank = 4, .vector_rank = 1 },
            .{ .doc_id = "d19", .title = "Rouille Garlic Emulsion", .bm25_rank = 2, .vector_rank = 5 },
            .{ .doc_id = "d27", .title = "Fennel & Orange Broth", .bm25_rank = 6, .vector_rank = 3 },
        },
    });
}
```

## Reference

From [`src/widget/hybrid_ranker.zig`](../../src/widget/hybrid_ranker.zig).

```zig
pub const HybridRanker = struct {
    title: []const u8 = "Hybrid RRF Ranker",
    lexical_weight: f64 = 0.4,
    rrf_k: u16 = 60,
    candidates: []const HybridCandidate = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No retrieval candidates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fused_success_style: Style = Style.default.withFg(.green).withBold(),
    lex_warning_style: Style = Style.default.withFg(.yellow),
    vec_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rrfScore(self: HybridRanker, c: HybridCandidate) f64;

    pub fn handleKey(self: *HybridRanker, key: Key) bool;

    pub fn handleMouse(self: *HybridRanker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HybridRanker, area: Rect, buf: *Buffer) void;
};

pub const HybridCandidate = struct {
    doc_id: []const u8,
    title: []const u8,
    bm25_rank: u16,
    vector_rank: u16,
};
```
