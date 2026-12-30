# RagChunks

`RagChunks`: passages retrieved for a prompt, with their match score, token
weight, and Space to include or drop each one.

![RagChunks](../screenshots/rag_chunks.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRagChunks(s: *Stage) !void {
    const included = try s.once([_]bool{ true, true, true, false, false });
    try s.widget(zui.ai.RagChunks{
        .included = included,
        .selected = 1,
        .chunks = &.{
            .{ .source = "recipes/broth.md:14", .excerpt = "simmer pork bones six hours", .score = 0.94, .tokens = 210 },
            .{ .source = "recipes/tare.md:8", .excerpt = "soy, mirin and dried kelp", .score = 0.87, .tokens = 145 },
            .{ .source = "notes/noodles.md:31", .excerpt = "alkaline water gives the bite", .score = 0.78, .tokens = 160 },
            .{ .source = "menu/drinks.md:4", .excerpt = "chilled jasmine or barley tea", .score = 0.51, .tokens = 90 },
            .{ .source = "roster/friday.md:19", .excerpt = "two cooks on the late shift", .score = 0.34, .tokens = 75 },
        },
    });
}
```

## Reference

From [`src/widget/rag_chunks.zig`](../../src/widget/rag_chunks.zig).

```zig
pub const RagChunks = struct {
    chunks: []const RagChunk = &.{},
    /// Which chunks go into the prompt; all of them when empty.
    included: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    bar_width: u16 = 5,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.cyan),
    key_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The chunk opened with Enter or a double click, once.
    pub fn takeOpened(self: *RagChunks) ?usize;

    /// Tokens across included chunks.
    pub fn activeTokens(self: RagChunks) u64;

    /// Space includes or excludes a chunk, and Enter opens it.
    pub fn handleKey(self: *RagChunks, key: Key, area: Rect) bool;

    /// Clicking the check mark toggles a chunk, a double click opens it, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *RagChunks, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RagChunks, area: Rect, buf: *Buffer) void;
};

pub const RagChunk = struct {
    source: []const u8,
    excerpt: []const u8 = "",
    /// Similarity from `0` to `1`.
    score: f64 = 0,
    tokens: u32 = 0,
};
```
