# SymbolOutline

`SymbolOutline`: the functions, types and other names in a file, with the
one that the cursor is in marked.

![SymbolOutline](../screenshots/symbol_outline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSymbolOutline(s: *Stage) !void {
    try s.widget(zui.code.SymbolOutline{
        .line = 27,
        .selected = 1,
        .symbols = &.{
            .{ .name = "Order", .kind = .type, .line = 8 },
            .{ .name = "table", .kind = .field, .line = 9, .depth = 1, .detail = "u8" },
            .{ .name = "dishes", .kind = .field, .line = 10, .depth = 1, .detail = "[]Dish" },
            .{ .name = "total", .line = 14, .depth = 1, .detail = "u32" },
            .{ .name = "serve", .line = 22 },
            .{ .name = "max_tables", .kind = .constant, .line = 40 },
            .{ .name = "serves soup first", .kind = .@"test", .line = 44 },
        },
    });
}
```

## Reference

From [`src/widget/symbol_outline.zig`](../../src/widget/symbol_outline.zig).

```zig
pub const SymbolOutline = struct {
    /// In the order of their lines.
    symbols: []const Symbol = &.{},
    /// Where the cursor of the editor is.
    line: ?usize = null,
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    focused: bool = true,
    show_lines: bool = true,
    empty_text: []const u8 = "No symbols",
    style: Style = .{},
    kind_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    guide_style: Style = Style.default.withDim(),
    current_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The symbol to go to, once.
    pub fn takeOpened(self: *SymbolOutline) ?usize;

    /// The symbol that `line` is in: the last one that starts before.
    pub fn current(self: SymbolOutline) ?usize;

    /// Selects the symbol that `line` is in, for an outline that goes along
    /// with the editor.
    pub fn follow(self: *SymbolOutline, area: Rect) void;

    /// The arrow and paging keys move, and Enter opens.
    pub fn handleKey(self: *SymbolOutline, key: Key, area: Rect) bool;

    /// A click opens a symbol, and the wheel scrolls.
    pub fn handleMouse(self: *SymbolOutline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SymbolOutline, area: Rect, buf: *Buffer) void;
};

pub const Symbol = struct {
    name: []const u8,
    kind: Kind = .function,
    /// The first line of it.
    line: usize = 0,
    /// How deep it is inside of others.
    depth: u16 = 0,
    /// Such as its type, after the name.
    detail: []const u8 = "",

    pub const Kind = enum {
        function,
        type,
        field,
        constant,
        variable,
        module,
        @"test",
    };
};
```
