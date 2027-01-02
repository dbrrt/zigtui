# QuickOpen

`QuickOpen`: fuzzy file, symbol, and line picker overlay (`Ctrl+P`) with
matched-character highlighting, relative path display, and mode prefix
detection (`>` commands, `@` symbols, `:` go-to-line).

![QuickOpen](../screenshots/quick_open.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQuickOpen(s: *Stage) !void {
    const qo = try s.keep(@as(zui.code.QuickOpen, .{
        .items = &.{
            .{ .id = 0, .name = "code_editor.zig", .path = "src/widget", .recent = true },
            .{ .id = 1, .name = "file_explorer.zig", .path = "src/widget" },
            .{ .id = 2, .name = "editor_tabs.zig", .path = "src/widget" },
            .{ .id = 3, .name = "command_palette.zig", .path = "src/widget" },
            .{ .id = 4, .name = "build.zig", .path = "." },
        },
        .max_rows = 4,
    }));
    if (s.first) {
        qo.open();
        for ("ed") |c| _ = qo.handleKey(.{ .code = .{ .char = c } });
    }
    try s.show(qo, s.area);
}
```

## Reference

From [`src/widget/quick_open.zig`](../../src/widget/quick_open.zig).

```zig
pub const QuickOpen = struct {
    items: []const QuickOpenItem = &.{},
    is_open: bool = false,
    query: Filter = .{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    placeholder: []const u8 = "Go to file... (> cmd, @ sym, : line)",
    max_rows: u16 = 10,
    max_width: u16 = 64,
    borders: block.BorderSet = .rounded,
    focused: bool = true,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    match_style: Style = Style.default.withFg(.cyan).withBold().withUnderline(),
    path_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.yellow),
    placeholder_style: Style = Style.default.withDim(),
    mode_style: Style = Style.default.withFg(.cyan).withBold(),
    border_style: Style = Style.default.withDim(),

    pub const max_items = 256;

    pub fn open(self: *QuickOpen) void;

    /// Returns the `id` of the chosen item, once.
    pub fn takeOpened(self: *QuickOpen) ?usize;

    /// Active mode inferred from the leading prefix character (`>`, `@`, `:`).
    pub fn mode(self: *const QuickOpen) QuickOpenMode;

    pub fn handleKey(self: *QuickOpen, key: Key) bool;

    pub fn handleMouse(self: *QuickOpen, event: MouseEvent, area: Rect) bool;

    /// Where to put the terminal's cursor when QuickOpen is open.
    pub fn cursorPosition(self: *const QuickOpen, area: Rect) ?geometry.Position;

    pub fn render(self: QuickOpen, area: Rect, buf: *Buffer) void;
};

pub const QuickOpenMode = enum {
    files,
    commands,
    symbols,
    line,
};

pub const QuickOpenItem = struct {
    /// Returned by `takeOpened`.
    id: usize,
    name: []const u8,
    /// Relative directory or container label shown muted beside `name`.
    path: []const u8 = "",
    badge: []const u8 = "",
    recent: bool = false,
};
```
