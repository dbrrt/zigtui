# RerankComparison

`RerankComparison`: before-and-after cross-encoder reranking list displaying
rank movement arrows (`▲+N`, `▼-N`, `=`), relevance bars, and cross scores.

![RerankComparison](../screenshots/rerank_comparison.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRerankComparison(s: *Stage) !void {
    try s.widget(zui.ai.RerankComparison{
        .title = "Cross-Encoder Rerank",
        .reranker_model = "bge-reranker-v2",
        .selected = 0,
        .hits = &.{
            .{ .title = "Classic Brown Veal Stock", .initial_rank = 6, .reranked_rank = 1, .score = 0.96 },
            .{ .title = "Demi-Glace 2:1 Reduction", .initial_rank = 2, .reranked_rank = 2, .score = 0.89 },
            .{ .title = "Roasted Bone Glace", .initial_rank = 5, .reranked_rank = 3, .score = 0.81 },
            .{ .title = "Quick Chicken Bouillon", .initial_rank = 1, .reranked_rank = 4, .score = 0.46 },
        },
    });
}
```

## Reference

From [`src/widget/rerank_comparison.zig`](../../src/widget/rerank_comparison.zig).

```zig
pub const RerankComparison = struct {
    title: []const u8 = "Cross-Encoder Rerank",
    reranker_model: []const u8 = "bge-reranker-v2",
    hits: []const RerankHit = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No reranked hits",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    promoted_success_style: Style = Style.default.withFg(.green).withBold(),
    demoted_danger_style: Style = Style.default.withFg(.red),
    steady_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rankDelta(h: RerankHit) i32;

    pub fn promotedCount(self: RerankComparison) usize;

    pub fn handleKey(self: *RerankComparison, key: Key) bool;

    pub fn handleMouse(self: *RerankComparison, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RerankComparison, area: Rect, buf: *Buffer) void;
};

pub const RerankHit = struct {
    title: []const u8,
    initial_rank: u16,
    reranked_rank: u16,
    score: f64,
};
```
