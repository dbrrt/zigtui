# KeyMenu

`KeyMenu`: key bindings laid out in aligned columns, as in the k9s
header. Fills top to bottom, then left to right. For a single footer
line use `KeyHints`.

![KeyMenu](../screenshots/key_menu.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKeyMenu(s: *Stage) !void {
    try s.widget(zui.KeyMenu{
        .hints = &.{
            .{ .key = "enter", .description = "View" },
            .{ .key = "n", .description = "New" },
            .{ .key = "e", .description = "Edit" },
            .{ .key = "/", .description = "Filter" },
            .{ .key = "ctrl-d", .description = "Delete" },
        },
        .key_style = Style.default.withFg(.bright_blue).withBold(),
    });
}
```

## Reference

From [`src/widget/key_menu.zig`](../../src/widget/key_menu.zig).

```zig
pub const KeyMenu = struct {
    hints: []const Hint,
    key_style: Style = Style.default.withBold(),
    description_style: Style = Style.default.withDim(),
    open: []const u8 = "<",
    close: []const u8 = ">",
    /// Blank columns between menu columns.
    column_gap: u16 = 3,

    /// Columns needed to show every hint in `height` rows.
    pub fn width(self: KeyMenu, height: u16) u16;

    /// A column that does not fit is dropped rather than cut mid-word.
    pub fn render(self: KeyMenu, area: Rect, buf: *Buffer) void;
};
```
