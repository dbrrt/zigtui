# QueryRewriteCard

`QueryRewriteCard`: multi-query retrieval expansion card displaying the
original user question alongside decomposed sub-queries and hit counts.

![QueryRewriteCard](../screenshots/query_rewrite_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQueryRewriteCard(s: *Stage) !void {
    try s.widget(zui.ai.QueryRewriteCard{
        .title = "Query Expansion",
        .original_query = "Why did my hollandaise split and how do I rescue it?",
        .selected = 0,
        .sub_queries = &.{
            .{ .strategy = "decomp", .query = "hollandaise emulsion breaking temperature", .hits = 14 },
            .{ .strategy = "hyde", .query = "whisk warm water or fresh yolk into split butter", .hits = 9 },
            .{ .strategy = "synonym", .query = "broken butter sauce phase inversion fix", .hits = 6 },
            .{ .strategy = "lexical", .query = "\"hollandaise rescue\" ratio", .hits = 0 },
        },
    });
}
```

## Reference

From [`src/widget/query_rewrite_card.zig`](../../src/widget/query_rewrite_card.zig).

```zig
pub const QueryRewriteCard = struct {
    title: []const u8 = "Query Expansion",
    original_query: []const u8 = "",
    sub_queries: []const SubQueryItem = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No expanded sub-queries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    orig_info_style: Style = Style.default.withFg(.cyan).withBold(),
    strategy_accent_style: Style = Style.default.withFg(.magenta),
    hits_success_style: Style = Style.default.withFg(.green).withBold(),
    zero_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalHits(self: QueryRewriteCard) u32;

    pub fn handleKey(self: *QueryRewriteCard, key: Key) bool;

    pub fn handleMouse(self: *QueryRewriteCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QueryRewriteCard, area: Rect, buf: *Buffer) void;
};

pub const SubQueryItem = struct {
    strategy: []const u8 = "expand",
    query: []const u8,
    hits: u16 = 0,
};
```
