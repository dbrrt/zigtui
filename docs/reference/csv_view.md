# CsvView

`CsvView`: delimited-text viewer with inferred column widths, sticky header,
right-aligned numbers, and horizontal/vertical scrolling without allocating.

![CsvView](../screenshots/csv_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCsvView(s: *Stage) !void {
    try s.widget(zui.CsvView{
        .selected = 0,
        .source =
        \\dish,station,covers,price,margin
        \\shoyu ramen,noodle,142,15.50,68%
        \\pork gyoza,fry,98,8.00,74%
        \\katsu curry,hot,64,17.00,65%
        \\matcha mochi,pastry,51,6.50,81%
        ,
    });
}
```

## Reference

From [`src/widget/csv_view.zig`](../../src/widget/csv_view.zig).

```zig
pub const CsvView = struct {
    source: []const u8 = "",
    delimiter: CsvDelimiter = .comma,
    show_header: bool = true,
    show_row_numbers: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    col_offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No rows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const max_columns = 16;

    /// Data row index chosen with Enter or double-click, once.
    pub fn takePicked(self: *CsvView) ?usize;

    pub fn handleKey(self: *CsvView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *CsvView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CsvView, area: Rect, buf: *Buffer) void;
};

pub const CsvDelimiter = enum {
    comma,
    tab,
    semicolon,
    pipe,

    pub fn byte(self: CsvDelimiter) u8;
};
```
