# CitationGraph

`CitationGraph`: grounding network linking generated answer claims on the
left to supporting retrieved source passages on the right.

![CitationGraph](../screenshots/citation_graph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCitationGraph(s: *Stage) !void {
    try s.widget(zui.ai.CitationGraph{
        .title = "Citation Grounding",
        .selected = 0,
        .links = &.{
            .{ .claim = "Duck confit cures 24h in salt", .source_id = "doc#4", .passage = "Cure legs 24-36h w/ thyme", .grounded = true },
            .{ .claim = "Poach gently in fat at 90C", .source_id = "doc#7", .passage = "Submerge in fat 88-92C", .grounded = true },
            .{ .claim = "Crisp skin in cast-iron pan", .source_id = "doc#9", .passage = "Sear skin-side 6m medium", .grounded = true },
            .{ .claim = "Broil under 340C salamander", .grounded = false },
        },
    });
}
```

## Reference

From [`src/widget/citation_graph.zig`](../../src/widget/citation_graph.zig).

```zig
pub const CitationGraph = struct {
    title: []const u8 = "Citation Grounding",
    links: []const ClaimLink = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No claim citations",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    grounded_success_style: Style = Style.default.withFg(.green).withBold(),
    ungrounded_danger_style: Style = Style.default.withFg(.red).withBold(),
    source_accent_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn groundedCount(self: CitationGraph) usize;

    pub fn handleKey(self: *CitationGraph, key: Key) bool;

    pub fn handleMouse(self: *CitationGraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CitationGraph, area: Rect, buf: *Buffer) void;
};

pub const ClaimLink = struct {
    claim: []const u8,
    source_id: []const u8 = "",
    passage: []const u8 = "",
    grounded: bool = true,
};
```
