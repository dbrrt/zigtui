# MultiSelect

`MultiSelect`: a scrolling list where any number of rows can be
checked. Unlike a column of `Checkbox`es it has one moving cursor,
which is what you want once the list is longer than a few rows.

![MultiSelect](../screenshots/multi_select.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMultiSelect(s: *Stage) !void {
    const checked = try s.keep([_]bool{ true, false, true, false });
    try s.widget(zui.MultiSelect{
        .options = &.{ "Ramen", "Pasta", "Tacos", "Pho" },
        .checked = checked,
        .cursor = 1,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/multi_select.zig`](../../src/widget/multi_select.zig).

```zig
pub const MultiSelect = struct {
    options: []const []const u8,
    /// One flag per option, owned by the caller. Entries past the end of
    /// `options` are ignored; a short slice simply limits what can be
    /// checked.
    checked: []bool,
    cursor: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    style: Style = .{},
    cursor_style: Style = Style.default.withReverse(),
    checked_symbol: []const u8 = "[x] ",
    unchecked_symbol: []const u8 = "[ ] ",
    /// The most that can be checked, or null for no limit. The others look
    /// disabled once it is reached.
    max_checked: ?usize = null,
    disabled_style: Style = Style.default.withDim(),
    /// `/` searches.
    searchable: bool = false,
    searching: bool = false,
    filter: Filter = .{},
    placeholder_style: Style = Style.default.withDim(),
    /// The option last toggled, where a range starts.
    anchor: ?usize = null,
    /// Rows Page Up and Page Down move by. `scrollToCursor` keeps it at
    /// the height of the list.
    page: u16 = 10,

    pub fn isChecked(self: MultiSelect, i: usize) bool;

    pub fn countChecked(self: MultiSelect) usize;

    /// Checks or unchecks an option. Does nothing when `max_checked` are
    /// checked already.
    pub fn toggleAt(self: *MultiSelect, i: usize) void;

    pub fn toggleCursor(self: *MultiSelect) void;

    /// Checks or unchecks all options that match the filter.
    pub fn setAll(self: *MultiSelect, value: bool) void;

    pub fn moveDown(self: *MultiSelect) void;

    pub fn moveUp(self: *MultiSelect) void;

    /// Up/Down, paging, Home and End move, and with Shift check what they
    /// pass over. Space toggles, `a` checks all and `n` clears all. With
    /// `searchable`, `/` starts a search, Enter ends it, and Escape drops
    /// it. Returns whether the key was consumed.
    pub fn handleKey(self: *MultiSelect, key: Key) bool;

    /// A left press toggles the option under it, and with Shift the range
    /// from the last one. The wheel scrolls. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *MultiSelect, event: MouseEvent, area: Rect) bool;

    /// `height` is that of the area passed to `render`.
    pub fn scrollToCursor(self: *MultiSelect, height: u16) void;

    pub fn render(self: MultiSelect, area: Rect, buf: *Buffer) void;
};
```
