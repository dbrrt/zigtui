# CloneDetector

`CloneDetector`: duplicate code-block pairs pairing token similarity score,
file line spans, and side-by-side snippet comparison.

![CloneDetector](../screenshots/clone_detector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCloneDetector(s: *Stage) !void {
    try s.widget(zui.code.CloneDetector{
        .title = "Clone Detector",
        .selected = 0,
        .pairs = &.{
            .{
                .left_loc = "hollandaise.zig:14..28",
                .right_loc = "bearnaise.zig:19..33",
                .similarity_pct = 97.0,
                .tokens = 86,
                .left_snippet = "whisk(yolks, lemon_ml)",
                .right_snippet = "whisk(yolks, vinegar_ml)",
            },
            .{
                .left_loc = "stock.zig:40..52",
                .right_loc = "broth.zig:22..34",
                .similarity_pct = 88.0,
                .tokens = 61,
                .left_snippet = "simmer(bones, 240)",
                .right_snippet = "simmer(mirepoix, 90)",
            },
            .{
                .left_loc = "pastry.zig:61..74",
                .right_loc = "tart.zig:35..48",
                .similarity_pct = 95.0,
                .tokens = 74,
                .left_snippet = "foldButter(layers, 6)",
                .right_snippet = "foldButter(layers, 4)",
            },
        },
    });
}
```

## Reference

From [`src/widget/clone_detector.zig`](../../src/widget/clone_detector.zig).

```zig
pub const CloneDetector = struct {
    title: []const u8 = "Clone Detector",
    pairs: []const ClonePair = &.{},
    selected: usize = 0,
    merge_requested: ?usize = null,
    show_snippets: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No duplicate blocks detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    exact_danger_style: Style = Style.default.withFg(.red).withBold(),
    near_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    token_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn exactCount(self: CloneDetector) usize;

    pub fn takeMerge(self: *CloneDetector) ?usize;

    pub fn handleKey(self: *CloneDetector, key: Key) bool;

    pub fn handleMouse(self: *CloneDetector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CloneDetector, area: Rect, buf: *Buffer) void;
};

pub const ClonePair = struct {
    left_loc: []const u8,
    right_loc: []const u8,
    similarity_pct: f32 = 100.0,
    tokens: u16 = 0,
    left_snippet: []const u8 = "",
    right_snippet: []const u8 = "",
};
```
