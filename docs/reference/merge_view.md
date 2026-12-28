# MergeView

`MergeView`: two versions of a text brought together, with a choice for
each conflict.

```zig
var merge = try zui.Merge.init(gpa, base, ours, theirs);
var choices: [64]zui.MergeChoice = @splat(.open);
view: zui.MergeView = .{ .chunks = merge.chunks, .choices = &choices },
```

![MergeView](../screenshots/merge_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMergeView(s: *Stage) !void {
    const merge = try s.once(if (s.first) try zui.Merge.init(s.arena, "# Menu\nramen 12\ntacos 9\n\nOpen daily\n", "# Menu\nramen 13\ntacos 9\n\nOpen daily\ntea 3\n", "# Menu\nramen 14\ntacos 9\n\nClosed on Monday\n") else undefined);
    const choices = try s.keep([_]zui.MergeChoice{ .theirs, .open });
    try s.widget(zui.MergeView{ .chunks = merge.chunks, .choices = choices, .current = 1, .focused = true });
}
```

## Reference

From [`src/widget/merge_view.zig`](../../src/widget/merge_view.zig).

```zig
pub const MergeView = struct {
    chunks: []const Chunk,
    /// One per conflict, owned by the caller. Conflicts past the end cannot
    /// be settled.
    choices: []MergeChoice,
    /// The conflict that keys act on.
    current: usize = 0,
    /// First visible row.
    offset: usize = 0,
    focused: bool = false,
    ours_name: []const u8 = "ours",
    theirs_name: []const u8 = "theirs",
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_style: Style = Style.default.withFg(.green),
    conflict_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    pub fn conflictCount(self: *const MergeView) usize;

    /// Conflicts still to settle.
    pub fn openCount(self: *const MergeView) usize;

    /// Writes the merged text. A conflict that is open gets the usual marks.
    pub fn write(self: *const MergeView, w: *std.Io.Writer) std.Io.Writer.Error!void;

    pub fn rowCount(self: *const MergeView) usize;

    /// Scrolls to the current conflict, with a little of what is above it.
    pub fn scrollToCurrent(self: *MergeView, area: Rect) void;

    /// n and p go to the next and the previous conflict. o takes ours, t
    /// theirs, b both, a the text before either, and u opens it again. Arrows
    /// and paging scroll. Returns whether the key was consumed.
    pub fn handleKey(self: *MergeView, key: Key, area: Rect) bool;

    /// A press on one version of a conflict takes it, and the wheel scrolls.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *MergeView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MergeView, area: Rect, buf: *Buffer) void;
};

/// `both` puts ours before theirs.
pub const MergeChoice = enum { open, ours, theirs, both, base };
```
