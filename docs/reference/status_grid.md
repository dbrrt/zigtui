# StatusGrid

`StatusGrid`: one mark per host or check, colored by how it does.

![StatusGrid](../screenshots/status_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStatusGrid(s: *Stage) !void {
    const items = try s.keep(@as([60]zui.StatusItem, @splat(.{ .name = "table" })));
    if (s.first) {
        items[7].level = .warning;
        items[21] = .{ .name = "oven-2", .level = .danger, .detail = "door open for 4 min" };
        items[35].level = .neutral;
        items[44].level = .warning;
    }
    try s.widget(zui.StatusGrid{ .items = items, .selected = 21 });
}
```

## Reference

From [`src/widget/status_grid.zig`](../../src/widget/status_grid.zig).

```zig
pub const StatusGrid = struct {
    items: []const StatusItem,
    selected: usize = 0,
    /// First visible row.
    offset: usize = 0,
    focused: bool = false,
    /// One sign for all items. Without it each level has its own, so that
    /// they can be told apart without color.
    symbol: ?[]const u8 = null,
    cell_width: u16 = 2,
    /// The name and the detail of the selected item, in the last row.
    show_detail: bool = true,
    selected_style: Style = Style.default.withReverse(),
    label_style: Style = Style.default.withBold(),
    detail_style: Style = Style.default.withDim(),

    /// How many items are at a level.
    pub fn count(self: StatusGrid, level: Level) usize;

    /// Arrows, Home and End move, and n goes to the next item that is at
    /// warning or danger. Returns whether the key was consumed.
    pub fn handleKey(self: *StatusGrid, key: Key, area: Rect) bool;

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *StatusGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StatusGrid, area: Rect, buf: *Buffer) void;
};

pub const StatusItem = struct {
    name: []const u8,
    level: Level = .success,
    /// Such as what is wrong.
    detail: []const u8 = "",
};
```
