# PathInput

`PathInput`: a path that completes from the file system.

It edits a `TextInput` from your model, and reads the folder when the
text changes. The folder is read right away, so on a slow network drive a
key can take as long as that.

![PathInput](../screenshots/path_input.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPathInput(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("src/widget/ta");
    const path = try s.keep(@as(zui.PathInput, .{ .input = input, .dir = std.Io.Dir.cwd(), .is_open = true, .highlight = 0, .focused = true }));
    if (s.first) {
        @memcpy(path.names[0..20], "table.ziptabs.zigtag");
        path.names[8] = 'g';
        path.ranges[0] = .{ .start = 0, .len = 9, .folder = false };
        path.ranges[1] = .{ .start = 9, .len = 8, .folder = false };
        path.ranges[2] = .{ .start = 17, .len = 3, .folder = true };
        path.len = 3;
    }
    const field = s.at(0, 0, 30, 1);
    try s.show(path, field);
    path.renderPopup(path.popupArea(field, s.area), s.buf);
}
```

## Reference

From [`src/widget/path_input.zig`](../../src/widget/path_input.zig).

```zig
pub const PathInput = struct {
    input: *TextInput,
    /// Where relative paths start.
    dir: Dir,
    /// Offer only folders.
    only_folders: bool = false,
    names: [max_bytes]u8 = undefined,
    ranges: [max_names]Range = undefined,
    len: usize = 0,
    /// There were more names than fit.
    truncated: bool = false,
    is_open: bool = false,
    highlight: ?usize = null,
    offset: usize = 0,
    focused: bool = false,
    max_popup_height: u16 = 8,
    borders: BorderSet = .plain,
    popup_style: Style = .{},
    popup_selected_style: Style = Style.default.withReverse(),
    folder_style: Style = Style.default.withFg(.blue),

    /// Names kept at a time.
    pub const max_names = 128;

    pub const max_bytes = 8192;

    /// Reads the names that the last part of the text can be completed to.
    /// The keys do this by themselves.
    pub fn refresh(self: *PathInput, io: std.Io) void;

    /// Tab completes as far as there is no choice, and then opens the list.
    /// There, arrows and Tab move, Enter takes a name and Escape closes.
    /// Returns whether the key was consumed. Tab is not when there is nothing
    /// to complete, so it can go to the next field.
    pub fn handleKey(self: *PathInput, key: Key, io: std.Io) !bool;

    /// A press on a name takes it, and one elsewhere closes the list.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *PathInput, event: MouseEvent, io: std.Io, field: Rect, popup: Rect) !bool;

    pub fn cursorPosition(self: *const PathInput, area: Rect) ?geometry.Position;

    pub fn render(self: PathInput, area: Rect, buf: *Buffer) void;

    /// Where the list goes. Empty when it is closed.
    pub fn popupArea(self: *const PathInput, field: Rect, screen: Rect) Rect;

    /// Draws the list. Call it after the rest of the frame.
    pub fn renderPopup(self: *const PathInput, area: Rect, buf: *Buffer) void;
};
```
