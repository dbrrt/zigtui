# DiffView

`DiffView`: a unified diff, as git writes it, in one column or side by
side, with the changed words marked.

`diff.unified` makes one from two texts.

![DiffView](../screenshots/diff_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDiffView(s: *Stage) !void {
    try s.widget(zui.DiffView{ .content =
        \\@@ -4,4 +4,5 @@ fn menu
        \\ .{ "Tea", 3 },
        \\-.{ "Ramen", 12 },
        \\+.{ "Ramen", 14 },
        \\+.{ "Pho", 11 },
        \\ .{ "Tacos", 9 },
        \\ .{ "Wine", 6 },
        \\
    });
}
```

## Reference

From [`src/widget/diff_view.zig`](../../src/widget/diff_view.zig).

```zig
pub const DiffView = struct {
    /// The diff. Lines outside hunks are drawn as they are.
    content: []const u8,
    mode: enum { unified, split } = .unified,
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    /// Mark what changed within a line.
    words: bool = true,
    line_numbers: bool = true,
    scroll: usize = 0,
    scroll_x: usize = 0,
    tab_width: u16 = 4,
    focused: bool = true,
    style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    added_match_style: Style = Style.default.withReverse(),
    removed_match_style: Style = Style.default.withReverse(),
    hunk_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withBold(),
    gutter_style: Style = Style.default.withDim(),

    pub fn rowCount(self: DiffView) usize;

    /// The row of the next hunk after `row`, or the one before it.
    pub fn findHunk(self: DiffView, row: usize, direction: enum { next, previous }) ?usize;

    /// Up, Down, paging, Home and End scroll, Left and Right go sideways,
    /// and n and p jump between hunks. Returns whether the key was consumed.
    pub fn handleKey(self: *DiffView, key: Key, area: Rect) bool;

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *DiffView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DiffView, area: Rect, buf: *Buffer) void;
};
```
