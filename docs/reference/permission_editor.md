# PermissionEditor

`PermissionEditor`: who may read, write and run a file, as boxes to check.
The number and the letters are below.

![PermissionEditor](../screenshots/permission_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPermissionEditor(s: *Stage) !void {
    try s.widget(zui.sys.PermissionEditor{ .mode = 0o757, .cursor = 4 });
}
```

## Reference

From [`src/widget/permission_editor.zig`](../../src/widget/permission_editor.zig).

```zig
pub const PermissionEditor = struct {
    /// The nine bits, such as 0o755.
    mode: u9 = 0o644,
    /// The box under the cursor, 0 to 8 from the top left.
    cursor: u8 = 0,
    focused: bool = true,
    style: Style = .{},
    on_style: Style = Style.default.withFg(.green),
    title_style: Style = Style.default.withDim(),
    /// Everybody may write.
    warning_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    /// Such as `rwxr-xr-x`.
    pub fn letters(self: PermissionEditor) [9]u8;

    /// The arrow keys move, Space and Enter change a box, and three digits
    /// from 0 to 7 change a row each.
    pub fn handleKey(self: *PermissionEditor, key: Key) bool;

    /// A click changes a box.
    pub fn handleMouse(self: *PermissionEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PermissionEditor, area: Rect, buf: *Buffer) void;
};
```
