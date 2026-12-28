# TransferList

`TransferList`: items on the left that can be moved to the right, and
back.

![TransferList](../screenshots/transfer_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTransferList(s: *Stage) !void {
    const chosen = try s.keep([_]bool{ false, true, false, true, false });
    try s.widget(zui.TransferList{ .items = &.{ "Egg", "Nori", "Corn", "Miso", "Chili" }, .chosen = chosen, .cursors = .{ 1, 0 }, .focused = true });
}
```

## Reference

From [`src/widget/transfer_list.zig`](../../src/widget/transfer_list.zig).

```zig
pub const TransferList = struct {
    items: []const []const u8,
    /// Which items are on the right, one flag per item, owned by the caller.
    chosen: []bool,
    side: Side = .left,
    /// Row of the cursor and first visible row, for each side.
    cursors: [2]usize = .{ 0, 0 },
    offsets: [2]usize = .{ 0, 0 },
    focused: bool = false,
    titles: [2][]const u8 = .{ "Available", "Chosen" },
    borders: BorderSet = .plain,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},

    pub const Side = enum { left, right };

    pub fn count(self: *const TransferList, side: Side) usize;

    /// Moves the item under the cursor to the other side.
    pub fn transfer(self: *TransferList) void;

    /// Moves everything to one side.
    pub fn transferAll(self: *TransferList, to: Side) void;

    /// Up, Down and paging move, Left and Right change sides. Enter or Space
    /// moves the item across, and a moves all of them. Returns whether the
    /// key was consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *TransferList, key: Key, area: Rect) bool;

    /// A left press goes to an item, a second one on it moves it across, and
    /// the wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *TransferList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TransferList, area: Rect, buf: *Buffer) void;
};
```
