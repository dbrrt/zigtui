# AnalyzerPreview

`AnalyzerPreview`: full-text search tokenizer pipeline showing raw surface
forms, normalized stems, token positions, and dropped stopword markers live.

![AnalyzerPreview](../screenshots/analyzer_preview.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAnalyzerPreview(s: *Stage) !void {
    try s.widget(zui.db.AnalyzerPreview{
        .analyzer_name = "Analyzer: culinary_en_stemmer",
        .tokens = &.{
            .{ .surface = "Braising", .stem = "brais", .position = 0, .char_span = "0..8" },
            .{ .surface = "in", .stem = "", .position = 1, .char_span = "9..11", .stopword_dropped = true },
            .{ .surface = "Shallots", .stem = "shallot|allium", .position = 2, .char_span = "12..20", .synonym_expanded = true },
        },
    });
}
```

## Reference

From [`src/widget/analyzer_preview.zig`](../../src/widget/analyzer_preview.zig).

```zig
pub const AnalyzerPreview = struct {
    analyzer_name: []const u8 = "Analyzer: culinary_en_stemmer",
    tokens: []const AnalyzedTokenRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_positions: bool = true,
    show_char_spans: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Enter sample text to preview analyzer tokens",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    indexed_success_style: Style = Style.default.withFg(.green),
    synonym_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    dropped_warning_style: Style = Style.default.withFg(.yellow),
    pos_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn indexedTokenCount(self: AnalyzerPreview) usize;

    pub fn droppedCount(self: AnalyzerPreview) usize;

    pub fn takeInspect(self: *AnalyzerPreview) ?usize;

    pub fn handleKey(self: *AnalyzerPreview, key: Key) bool;

    pub fn handleMouse(self: *AnalyzerPreview, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AnalyzerPreview, area: Rect, buf: *Buffer) void;
};

pub const AnalyzedTokenRow = struct {
    surface: []const u8,
    stem: []const u8,
    position: u16 = 0,
    char_span: []const u8 = "0..4",
    stopword_dropped: bool = false,
    synonym_expanded: bool = false,
};
```
