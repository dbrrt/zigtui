# Card

`Card`: a box with a header, a body and a footer, ruled off from each
other. Render the body into `bodyArea`.

![Card](../screenshots/card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCard(s: *Stage) !void {
    const card = try s.keep(@as(zui.Card, .{
        .header = .{ .text = "Order 42" },
        .extra = .{ .text = "19:04" },
        .footer = .{ .text = "table 7" },
    }));
    try s.show(card, s.area);
    _ = try s.on(card.bodyArea(s.area), zui.Paragraph{ .content = "2 Ramen\n1 Tea" });
}
```

## Reference

From [`src/widget/card.zig`](../../src/widget/card.zig).

```zig
pub const Card = struct {
    /// Rows at the top and bottom, left out when null.
    header: ?Content = null,
    /// At the right end of the header.
    extra: ?Content = null,
    footer: ?Content = null,
    borders: block_mod.BorderSet = .rounded,
    padding: block_mod.Padding = .symmetric(1, 0),
    focused: bool = false,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    footer_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},

    pub fn bodyArea(self: Card, area: Rect) Rect;

    /// Height it needs around a body of this height.
    pub fn height(self: Card, body_height: u16) u16;

    pub fn render(self: Card, area: Rect, buf: *Buffer) void;
};
```
