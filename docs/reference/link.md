# Link

`Link`: text that opens something.

Terminals with support for OSC 8 make it clickable by themselves. For the
others, open `url` when `handleKey` or `handleMouse` says so.

![Link](../screenshots/link.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLink(s: *Stage) !void {
    s.text(0, 0, "Read the ");
    _ = try s.on(s.at(9, 0, 15, 1), zui.Link{ .url = "https://ziglang.org", .label = .{ .text = "Zig docs" } });
    _ = try s.on(s.at(0, 1, 24, 1), zui.Link{ .url = "https://ziglang.org" });
}
```

## Reference

From [`src/widget/link.zig`](../../src/widget/link.zig).

```zig
pub const Link = struct {
    url: []const u8,
    /// Defaults to the address.
    label: ?Content = null,
    focused: bool = false,
    style: Style = Style.default.withFg(.blue).withUnderline(),
    focused_style: Style = Style.default.withReverse(),
    /// Also write the address after a label, for terminals without links.
    show_url: bool = false,
    help_style: Style = Style.default.withDim(),

    pub fn width(self: Link) u16;

    /// Enter opens it. Returns whether to do so.
    pub fn handleKey(self: Link, key: Key) bool;

    /// Returns whether a left press on the text says to open it.
    pub fn handleMouse(self: Link, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Link, area: Rect, buf: *Buffer) void;
};
```
