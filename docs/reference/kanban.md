# Kanban

`Kanban`: cards in columns, moved by keys or by dragging.

![Kanban](../screenshots/kanban.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKanban(s: *Stage) !void {
    const cards = try s.keep([_]zui.KanbanCard{
        .{ .title = "Order 43", .detail = "table 2" },
        .{ .title = "Order 44", .detail = "take away" },
        .{ .title = "Order 42", .detail = "table 7", .column = 1 },
        .{ .title = "Order 40", .detail = "table 1", .column = 2 },
    });
    try s.widget(zui.Kanban{ .columns = &.{ "New", "Cooking", "Done" }, .cards = cards, .selected = 2, .column = 1, .focused = true });
}
```

## Reference

From [`src/widget/kanban.zig`](../../src/widget/kanban.zig).

```zig
pub const Kanban = struct {
    columns: []const []const u8,
    /// All cards, in the order they have within their column. Moving a card
    /// changes this slice.
    cards: []KanbanCard,
    /// Index into `cards`.
    selected: usize = 0,
    /// Column of the cursor. It can be one without cards.
    column: usize = 0,
    /// First card shown in each column, for the first ones.
    offsets: [max_columns]usize = @splat(0),
    /// The card under the pointer is being dragged.
    dragging: bool = false,
    focused: bool = false,
    title_style: Style = Style.default.withBold(),
    detail_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),

    pub const max_columns = 16;

    pub fn countIn(self: *const Kanban, column: usize) usize;

    /// The card the cursor is on.
    pub fn current(self: *const Kanban) ?usize;

    /// Puts a card at a place in a column, and selects it.
    pub fn moveCard(self: *Kanban, card: usize, column: usize, place: usize) void;

    /// Arrows go from card to card, and with Shift they take the card along.
    /// H, J, K and L do the same as Shift with the arrows. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Kanban, key: Key, area: Rect) bool;

    /// Scrolls so that the current card is visible.
    pub fn scrollToSelected(self: *Kanban, area: Rect) void;

    /// A left press selects a card, and dragging it moves it. The wheel
    /// scrolls a column. Returns whether the event was consumed.
    pub fn handleMouse(self: *Kanban, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Kanban, area: Rect, buf: *Buffer) void;
};

pub const KanbanCard = struct {
    title: []const u8,
    /// A second line.
    detail: []const u8 = "",
    /// Index of the column it is in.
    column: usize = 0,
    /// Free for callers, to tell cards apart after they moved.
    id: u32 = 0,
    style: Style = .{},
};
```
