# Table

`Table`: columns with a header row and a selectable body.

The simple form is `header`, `rows` and `widths`, all plain strings.
`columns` replaces the first and last of those and adds options per
column. `cells` holds styled content, and a `source` makes each cell when
it is needed.

![Table](../screenshots/table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTable(s: *Stage) !void {
    const rows = [_][]const []const u8{
        &.{ "Ramen", "12", "¥800" },
        &.{ "Pasta", "31", "€9.50" },
        &.{ "Tacos", "0", "$3.00" },
        &.{ "Sushi", "7", "¥1200" },
    };
    try s.widget(zui.Table{
        .columns = &.{
            .{ .title = "item" },
            .{ .title = "qty", .width = .{ .length = 6 }, .alignment = .right },
            .{ .title = "price", .width = .{ .length = 7 }, .alignment = .right },
        },
        .rows = &rows,
        .order = &.{ 2, 3, 0, 1 },
        .sort = .{ .column = 1 },
        .footer = &.{ "total", "50" },
        .selected = 1,
        .selected_style = Style.default.withFg(.black).withBg(.cyan),
    });
}
```

## Reference

From [`src/widget/table.zig`](../../src/widget/table.zig).

```zig
pub const Table = struct {
    /// One title per column.
    header: []const []const u8 = &.{},
    /// Row-major cells; short rows are padded with blanks.
    rows: []const []const []const u8 = &.{},
    /// Width rule per column. When empty, columns share the width evenly.
    widths: []const Constraint = &.{},
    /// Used instead of `header` and `widths` when not empty.
    columns: []const TableColumn = &.{},
    /// Used instead of `rows` when not empty.
    cells: []const []const Content = &.{},
    /// Used instead of both. Needs `columns` or a `header`.
    source: ?TableSource = null,
    /// Stays below the body, for totals.
    footer: []const []const u8 = &.{},
    /// The selected row, counted as shown. `selectedRow` gives its index in
    /// the data.
    selected: ?usize = null,
    selected_column: usize = 0,
    /// What the selection covers.
    select: enum { row, column, cell } = .row,
    /// Whether `handleKey` reacts.
    focused: bool = true,
    offset: usize = 0,
    /// Rows Page Up and Page Down move by. Scrolling keeps it current.
    page: u16 = 10,
    /// Indexes of the rows in the order to show them, see `applySort`.
    order: ?[]const usize = null,
    /// Marks the header of a column.
    sort: ?TableSort = null,
    /// A click on a title changes `sort`. Call `applySort` when it did.
    sortable: bool = false,
    /// Let columns keep their full width and scroll sideways, instead of
    /// fitting them in. A `.fill` column then takes `fill_width`.
    sideways: bool = false,
    fill_width: u16 = 16,
    /// First column shown after the frozen ones.
    column_offset: usize = 0,
    /// Columns that stay in place at the left.
    frozen: usize = 0,
    /// Widths the user chose, one per column, 0 for none. When given, the
    /// gap after a title can be dragged.
    resized: []u16 = &.{},
    dragging: ?usize = null,
    style: Style = .{},
    /// Style per row, replacing `style`. Rows past the end keep `style`.
    row_styles: []const Style = &.{},
    header_style: Style = Style.default.withBold(),
    footer_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    /// Blank columns between adjacent cells.
    column_gap: u16 = 1,
    /// Marks a cell that was cut.
    ellipsis: []const u8 = "",

    /// Columns are laid out into this many slots without allocating;
    /// extra columns are not rendered.
    pub const max_columns = 128;

    pub fn count(self: Table) usize;

    /// The index in the data of a row as shown.
    pub fn dataRow(self: Table, row: usize) usize;

    /// The index in the data of the selected row.
    pub fn selectedRow(self: Table) ?usize;

    /// The content of a cell, by its row in the data. `scratch` may hold its
    /// text. Blank for a row that is not there, such as one that `order` still
    /// lists.
    pub fn cellContent(self: Table, data_row: usize, column: usize, scratch: []u8) Content;

    pub fn columnCount(self: Table) usize;

    /// Where the rows go, between the header and the footer.
    pub fn bodyArea(self: Table, area: Rect) Rect;

    pub fn render(self: Table, area: Rect, buf: *Buffer) void;

    /// Where the cell of a row, as shown, and a column is drawn. Null when it
    /// is not on screen.
    pub fn cellArea(self: Table, area: Rect, row: usize, column: usize) ?Rect;

    /// Adjusts `offset` so the selection is visible. `height` is the
    /// full area height; the header and footer are accounted for.
    ///
    /// Use `fit` for a table with wrapped cells or `sideways`.
    pub fn scrollToSelected(self: *Table, height: u16) void;

    /// Scrolls down and sideways so the selection is visible in `area`.
    pub fn fit(self: *Table, area: Rect) void;

    /// Arrows, Page Up and Down, Home and End move the selection. Left and
    /// Right move by column, or scroll a `sideways` table. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Table, key: Key) bool;

    /// A left press selects what is under it, and the wheel scrolls. In the
    /// header, a press on a title sorts and a drag on a gap resizes, if
    /// `sortable` and `resized` allow it. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    ///
    /// The wheel moves `offset` and leaves the selection alone, so call
    /// `scrollToSelected` when a key moves the selection, not every frame.
    pub fn handleMouse(self: *Table, event: MouseEvent, area: Rect) bool;

    /// Fills `order`, one entry per row, by the column in `sort`, and shows
    /// the rows that way. The data stays where it is, and the selection on
    /// the same row of it. Without a `sort` it is the order of the data.
    ///
    /// Numbers sort by value and everything else as text, ignoring the case
    /// of ASCII letters. Rows that are equal keep their order.
    pub fn applySort(self: *Table, order: []usize) void;

    pub fn selectNext(self: *Table) void;

    pub fn selectPrevious(self: *Table) void;
};

pub const TableColumn = struct {
    title: []const u8 = "",
    width: Constraint = .fill,
    alignment: rich.Alignment = .left,
    hidden: bool = false,
    /// Continue long cells on further lines, making the row higher. Draw
    /// such a table with `fit`.
    wrap: bool = false,
};

/// Makes cells on demand, so a long table costs only what is on screen.
pub const TableSource = struct {
    context: *const anyopaque,
    count: usize,
    /// The content of a cell. Text can be formatted into `scratch`, which
    /// is valid until the next call.
    cellAt: *const fn (context: *const anyopaque, row: usize, column: usize, scratch: []u8) Content,
};

pub const TableSort = struct { column: usize, descending: bool = false };
```
