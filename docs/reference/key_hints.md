# KeyHints

`KeyHints`: the key/description footer most TUIs carry.

![KeyHints](../screenshots/key_hints.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKeyHints(s: *Stage) !void {
    try s.widget(zui.KeyHints{
        .hints = &.{
            .{ .key = "↑↓", .description = "move" },
            .{ .key = "tab", .description = "switch" },
            .{ .key = "q", .description = "quit" },
        },
        .alignment = .center,
    });
}
```

## Reference

From [`src/widget/key_hints.zig`](../../src/widget/key_hints.zig).

```zig
pub const KeyHints = struct {
    hints: []const Hint,
    style: Style = .{},
    key_style: Style = Style.default.withBold(),
    description_style: Style = Style.default.withDim(),
    separator: []const u8 = " · ",
    /// Between a key and its description.
    gap: []const u8 = " ",
    alignment: enum { left, center, right } = .left,

    /// Total columns needed to render every hint.
    pub fn width(self: KeyHints) u16;

    pub fn render(self: KeyHints, area: Rect, buf: *Buffer) void;
};

pub const Hint = struct {
    key: []const u8,
    description: []const u8,
};
```
