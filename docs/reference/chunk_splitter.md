# ChunkSplitter

`ChunkSplitter`: live document chunking preview marking chunk boundaries,
token budgets, budget-overflow warnings, and overlap regions.

![ChunkSplitter](../screenshots/chunk_splitter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawChunkSplitter(s: *Stage) !void {
    try s.widget(zui.ai.ChunkSplitter{
        .title = "Cookbook Chunker",
        .chunk_size = 256,
        .overlap_size = 32,
        .selected = 1,
        .chunks = &.{
            .{ .index = 1, .tokens = 244, .overlap_tokens = 0, .excerpt = "Ch.3: Brown Stocks and Mother Sauces..." },
            .{ .index = 2, .tokens = 252, .overlap_tokens = 32, .excerpt = "...simmer roasted veal bones 8h, skim..." },
            .{ .index = 3, .tokens = 278, .overlap_tokens = 32, .excerpt = "...reduce espagnole with mirepoix..." },
            .{ .index = 4, .tokens = 198, .overlap_tokens = 32, .excerpt = "...strain through chinois and chill." },
        },
    });
}
```

## Reference

From [`src/widget/chunk_splitter.zig`](../../src/widget/chunk_splitter.zig).

```zig
pub const ChunkSplitter = struct {
    title: []const u8 = "Chunk Splitter",
    chunk_size: u16 = 256,
    overlap_size: u16 = 32,
    chunks: []const SplitChunk = &.{},
    selected: usize = 0,
    show_overlap: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No document chunks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    chunk_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    overlap_warning_style: Style = Style.default.withFg(.yellow),
    over_danger_style: Style = Style.default.withFg(.red).withBold(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalTokens(self: ChunkSplitter) u64;

    pub fn overflowCount(self: ChunkSplitter) usize;

    pub fn handleKey(self: *ChunkSplitter, key: Key) bool;

    pub fn handleMouse(self: *ChunkSplitter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ChunkSplitter, area: Rect, buf: *Buffer) void;
};

pub const SplitChunk = struct {
    index: u16,
    tokens: u16,
    overlap_tokens: u16 = 0,
    excerpt: []const u8,
};
```
