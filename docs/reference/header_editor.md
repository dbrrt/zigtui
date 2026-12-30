# HeaderEditor

`HeaderEditor`: names and values to send, such as HTTP headers or form
fields, each of which can be left out for a while.

![HeaderEditor](../screenshots/header_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHeaderEditor(s: *Stage) !void {
    const entries = try s.once([_]zui.net.HeaderEntry{
        .{ .name = "Accept", .value = "application/json" },
        .{ .name = "Authorization", .value = "Bearer soup", .secret = true },
        .{ .name = "X-Table", .value = "7" },
        .{ .name = "X-Table", .value = "9" },
        .{ .name = "Cache-Control", .value = "no-cache", .enabled = false },
    });
    try s.widget(zui.net.HeaderEditor{ .entries = entries, .selected = 1 });
}
```

## Reference

From [`src/widget/header_editor.zig`](../../src/widget/header_editor.zig).

```zig
pub const HeaderEditor = struct {
    /// The application changes the names and values. Space changes `enabled`.
    entries: []HeaderEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// Shows the secret under the cursor.
    revealed: bool = false,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.cyan),
    on_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, remove: usize };

    pub fn takeRequest(self: *HeaderEditor) ?Request;

    /// Enter edits an entry or adds one in the last row, Space turns it on or
    /// off, `x` removes it, and `v` reveals a secret.
    pub fn handleKey(self: *HeaderEditor, key: Key, area: Rect) bool;

    /// A click selects, one on the box turns an entry on or off, a double
    /// click edits, and the wheel scrolls.
    pub fn handleMouse(self: *HeaderEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HeaderEditor, area: Rect, buf: *Buffer) void;
};

pub const HeaderEntry = struct {
    name: []const u8,
    value: []const u8 = "",
    enabled: bool = true,
    /// The value is drawn as dots until it is revealed.
    secret: bool = false,
};
```
