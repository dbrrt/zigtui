# WatchList

`WatchList`: debugger watch expressions with their current value, a mark
when one changed since the last stop, and a row to add another.

![WatchList](../screenshots/watch_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWatchList(s: *Stage) !void {
    try s.widget(zui.dev.WatchList{
        .selected = 1,
        .watches = &.{
            .{ .expr = "table.guests", .value = "4", .type_name = "u8" },
            .{ .expr = "order.total_yen", .value = "3850", .type_name = "u32", .changed = true },
            .{ .expr = "broth.temp_c", .value = "96.4", .type_name = "f32", .changed = true },
            .{ .expr = "ticket.next.id", .value = "null dereference", .is_error = true },
        },
    });
}
```

## Reference

From [`src/widget/watch_list.zig`](../../src/widget/watch_list.zig).

```zig
pub const WatchList = struct {
    watches: []const WatchExpr = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan),
    changed_style: Style = Style.default.withFg(.yellow).withBold(),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, remove: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *WatchList) ?Request;

    /// Enter edits a watch or adds one on the last row, `n` adds one from
    /// anywhere, and `x` or Delete removes it.
    pub fn handleKey(self: *WatchList, key: Key, area: Rect) bool;

    /// A click selects (or adds on the last row), a double click edits, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *WatchList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WatchList, area: Rect, buf: *Buffer) void;
};

pub const WatchExpr = struct {
    expr: []const u8,
    value: []const u8 = "",
    type_name: []const u8 = "",
    changed: bool = false,
    is_error: bool = false,
};
```
