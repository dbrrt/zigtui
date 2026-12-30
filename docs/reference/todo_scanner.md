# TodoScanner

`TodoScanner`: `TODO`, `FIXME`, `HACK`, and `NOTE` comments found across a
codebase with their file, line, and Enter to jump to them.

![TodoScanner](../screenshots/todo_scanner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTodoScanner(s: *Stage) !void {
    try s.widget(zui.code.TodoScanner{
        .selected = 0,
        .items = &.{
            .{ .kind = .fixme, .text = "retry printer socket on EPIPE", .file = "ticket.zig", .line = 84, .author = "ken" },
            .{ .kind = .hack, .text = "round split bill pennies last", .file = "pay.zig", .line = 129 },
            .{ .kind = .todo, .text = "cache seasonal pairing list", .file = "wine.zig", .line = 37, .author = "mio" },
            .{ .kind = .note, .text = "broth timer ticks in UTC", .file = "clock.zig", .line = 15 },
        },
    });
}
```

## Reference

From [`src/widget/todo_scanner.zig`](../../src/widget/todo_scanner.zig).

```zig
pub const TodoScanner = struct {
    items: []const TodoComment = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No TODO comments",
    focused: bool = true,
    style: Style = .{},
    todo_style: Style = Style.default.withFg(.cyan),
    fixme_style: Style = Style.default.withFg(.red).withBold(),
    hack_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Comment the user asked to jump to, once.
    pub fn takePicked(self: *TodoScanner) ?usize;

    pub fn handleKey(self: *TodoScanner, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *TodoScanner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TodoScanner, area: Rect, buf: *Buffer) void;
};

pub const TodoComment = struct {
    kind: enum { todo, fixme, hack, note } = .todo,
    text: []const u8,
    file: []const u8 = "",
    line: u32 = 0,
    author: []const u8 = "",
};
```
