# JsonView

`JsonView`: a JSON document as a tree that folds.

It reads the source again for each frame and allocates nothing. Several
documents after each other, as in JSON Lines, work too.

![JsonView](../screenshots/json_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawJsonView(s: *Stage) !void {
    try s.widget(zui.JsonView{
        .content = "{\"id\": 42, \"paid\": true, \"items\": [{\"dish\": \"Ramen\", \"count\": 2}, {}], \"table\": {\"number\": 7}}",
        .open_depth = 3,
        .selected = 5,
    });
}
```

## Reference

From [`src/widget/json_view.zig`](../../src/widget/json_view.zig).

```zig
pub const JsonView = struct {
    content: []const u8,
    /// Selected row, among the visible ones.
    selected: usize = 0,
    offset: usize = 0,
    /// Objects and arrays above this depth start open.
    open_depth: u16 = 1,
    /// Where those that were opened or closed by hand start in `content`.
    toggled: [max_toggled]usize = undefined,
    n_toggled: usize = 0,
    focused: bool = true,
    indent: u16 = 2,
    colors: syntax.Colors = .{},
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    marker_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",

    /// Most values that can differ from `open_depth`.
    pub const max_toggled = 256;

    /// Values nested deeper than this stay closed.
    pub const max_depth = 64;

    /// Opens everything down to a depth, and closes the rest.
    pub fn openTo(self: *JsonView, depth: u16) void;

    pub fn rowCount(self: *const JsonView) usize;

    /// The source of the selected value, to copy it.
    pub fn selectedValue(self: *const JsonView) ?[]const u8;

    /// The way to the selected value, such as `$.items[2].name`, in `out`.
    /// Cut off when it does not fit.
    pub fn path(self: *const JsonView, out: []u8) []const u8;

    pub fn scrollToSelected(self: *JsonView, height: u16) void;

    /// Up, Down, paging, Home and End move. Right opens a value, then goes
    /// into it. Left closes it, then goes to the one around it. Enter and
    /// Space open or close. Returns whether the key was consumed.
    pub fn handleKey(self: *JsonView, key: Key, area: Rect) bool;

    /// A left press selects, on the symbol also opens or closes, and the
    /// wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *JsonView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: JsonView, area: Rect, buf: *Buffer) void;
};
```
