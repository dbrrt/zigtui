# RenamePreview

`RenamePreview`: occurrences of a symbol about to be renamed, with Space to
skip individual sites and Enter to apply the rest.

![RenamePreview](../screenshots/rename_preview.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRenamePreview(s: *Stage) !void {
    const checked = try s.once([_]bool{ true, true, false, true });
    try s.widget(zui.code.RenamePreview{
        .from = "dish",
        .to = "course",
        .checked = checked,
        .selected = 1,
        .edits = &.{
            .{ .file = "src/menu.zig", .line = 18, .snippet = "pub fn add(dish: Entry) void {" },
            .{ .file = "src/orders.zig", .line = 42, .snippet = "bill += dish.price * qty;" },
            .{ .file = "src/wash.zig", .line = 9, .snippet = "rack.put(dish); // plate" },
            .{ .file = "src/print.zig", .line = 77, .snippet = "line(w, dish.title);" },
        },
    });
}
```

## Reference

From [`src/widget/rename_preview.zig`](../../src/widget/rename_preview.zig).

```zig
pub const RenamePreview = struct {
    from: []const u8 = "",
    to: []const u8 = "",
    edits: []const RenameEdit = &.{},
    /// Sites to change; all of them when empty.
    checked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    decision: ?Decision = null,
    focused: bool = true,
    style: Style = .{},
    old_style: Style = Style.default.withFg(.red),
    new_style: Style = Style.default.withFg(.green).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Decision = enum { apply, cancel };

    /// Whether the user applied or cancelled the rename, once.
    pub fn takeDecision(self: *RenamePreview) ?Decision;

    /// How many occurrences will be changed.
    pub fn activeCount(self: RenamePreview) usize;

    /// Space toggles an occurrence, `a` toggles all of them, Enter applies,
    /// and Escape cancels.
    pub fn handleKey(self: *RenamePreview, key: Key, area: Rect) bool;

    /// Clicking the check mark toggles a site, a double click applies, and the
    /// wheel scrolls.
    pub fn handleMouse(self: *RenamePreview, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RenamePreview, area: Rect, buf: *Buffer) void;
};

pub const RenameEdit = struct {
    file: []const u8,
    line: u32 = 1,
    snippet: []const u8 = "",
};
```
