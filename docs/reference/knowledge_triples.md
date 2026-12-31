# KnowledgeTriples

`KnowledgeTriples`: extracted `(subject, predicate, object)` knowledge-graph
facts table displaying confidence scores and source-document jump requests.

![KnowledgeTriples](../screenshots/knowledge_triples.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKnowledgeTriples(s: *Stage) !void {
    try s.widget(zui.ai.KnowledgeTriples{
        .title = "Culinary Graph Facts",
        .selected = 0,
        .triples = &.{
            .{ .subject = "Hollandaise", .predicate = "emulsifies", .object = "Yolk + Butter", .confidence = 0.98, .source = "ch4:p12" },
            .{ .subject = "Bearnaise", .predicate = "derives_from", .object = "Hollandaise", .confidence = 0.95, .source = "ch4:p19" },
            .{ .subject = "Tarragon", .predicate = "flavors", .object = "Bearnaise", .confidence = 0.91, .source = "ch4:p20" },
            .{ .subject = "Choron", .predicate = "adds", .object = "Tomato Concasse", .confidence = 0.72, .source = "ch4:p24" },
        },
    });
}
```

## Reference

From [`src/widget/knowledge_triples.zig`](../../src/widget/knowledge_triples.zig).

```zig
pub const KnowledgeTriples = struct {
    title: []const u8 = "Knowledge Triples",
    triples: []const KnowledgeTriple = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_source: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No extracted triples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    subject_info_style: Style = Style.default.withFg(.cyan).withBold(),
    predicate_accent_style: Style = Style.default.withFg(.magenta),
    object_success_style: Style = Style.default.withFg(.green),
    low_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeJump(self: *KnowledgeTriples) ?usize;

    pub fn meanConfidence(self: KnowledgeTriples) f64;

    pub fn handleKey(self: *KnowledgeTriples, key: Key) bool;

    pub fn handleMouse(self: *KnowledgeTriples, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KnowledgeTriples, area: Rect, buf: *Buffer) void;
};

pub const KnowledgeTriple = struct {
    subject: []const u8,
    predicate: []const u8,
    object: []const u8,
    confidence: f64 = 1.0,
    source: []const u8 = "",
};
```
