# List

`List`: a vertical list with selection and scrolling.

Give it plain strings in `items`, or `entries` for styled and multi-line
items, headings and separators, or a `source` that makes each row when it
is needed.

![List](../screenshots/list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawList(s: *Stage) !void {
    try s.widget(zui.List{
        .entries = &.{
            .{ .content = .{ .text = "Mains" }, .kind = .heading },
            .{ .content = .{ .text = "Ramen" }, .more = &.{.{ .spans = &.{.{ .text = "pork, egg, nori", .style = Style.default.withDim() }} }} },
            .{ .content = .{ .text = "Pasta" }, .disabled = true },
            .{ .kind = .separator },
            .{ .content = .{ .text = "Tea" } },
        },
        .selected = 1,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    });
}
```

## Reference

From [`src/widget/list.zig`](../../src/widget/list.zig).

```zig
pub const List = struct {
    items: []const []const u8 = &.{},
    /// Used instead of `items` when not empty.
    entries: []const ListEntry = &.{},
    /// Used instead of both.
    source: ?ListSource = null,
    /// Index of the selected item, or null for no selection.
    selected: ?usize = null,
    /// Whether `handleKey` reacts.
    focused: bool = true,
    /// Letters and digits jump to the next item starting with them.
    type_to_jump: bool = false,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    heading_style: Style = Style.default.withBold(),
    disabled_style: Style = Style.default.withDim(),
    /// Rendered in front of the selected item; blank space of the same
    /// width is reserved in front of the others so text stays aligned.
    highlight_symbol: []const u8 = "> ",
    separator_symbol: []const u8 = "─",
    /// Marks an item that was cut.
    ellipsis: []const u8 = "",
    /// First visible item, for scrolling.
    offset: usize = 0,
    /// Rows Page Up and Page Down move by. `scrollToSelected` keeps it at
    /// the height of the list.
    page: u16 = 10,

    pub fn count(self: List) usize;

    /// For the scrolling of rows of different heights.
    pub fn heightOf(self: List, i: usize) u16;

    pub fn render(self: List, area: Rect, buf: *Buffer) void;

    /// Adjusts `offset` so `selected` is visible within `height` rows.
    /// Call before rendering when the selection has moved.
    pub fn scrollToSelected(self: *List, height: u16) void;

    /// Arrows, Page Up and Down, Home and End move the selection. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *List, key: Key) bool;

    /// A left press selects the item under it, and the wheel scrolls.
    /// Returns whether the event was consumed. `area` is the one passed to
    /// `render`.
    ///
    /// The wheel moves `offset` and leaves the selection alone, so call
    /// `scrollToSelected` when a key moves the selection, not every frame.
    pub fn handleMouse(self: *List, event: MouseEvent, area: Rect) bool;

    pub fn moveSelection(self: *List, move: Viewport.Move) void;

    /// Selects the next item starting with `char`, in either case. Goes
    /// round to the start. Returns whether there is one.
    pub fn jumpTo(self: *List, char: u21) bool;

    /// Moves the selection down one item, stopping at the end.
    pub fn selectNext(self: *List) void;

    /// Moves the selection up one item, stopping at the start.
    pub fn selectPrevious(self: *List) void;
};

/// One row of a `List`. It may be several lines high.
pub const ListEntry = struct {
    content: Content = .{ .text = "" },
    /// Further lines under the first.
    more: []const rich.Line = &.{},
    kind: enum { item, heading, separator } = .item,
    /// Shown, but passed over by the selection.
    disabled: bool = false,
};

/// Makes entries on demand, so a long list costs only what is on screen.
pub const ListSource = struct {
    context: *const anyopaque,
    count: usize,
    /// The entry at an index. Text can be formatted into `scratch`, which
    /// is valid until the next call.
    entryAt: *const fn (context: *const anyopaque, index: usize, scratch: []u8) ListEntry,
};
```
