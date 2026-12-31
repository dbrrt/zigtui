# HoverCard

`HoverCard`: floating symbol documentation and type-signature popover with
scrollable documentation lines and a go-to-type action.

![HoverCard](../screenshots/hover_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHoverCard(s: *Stage) !void {
    try s.widget(zui.code.HoverCard{
        .symbol = "whiskEmulsion",
        .kind_badge = "fn",
        .signature = "fn (temp_c: f32, butter_ml: u16) !Sauce",
        .doc_lines = &.{
            "Emulsifies warm clarified butter into egg yolks.",
            "Returns `error.BrokenSauce` above 64.5C.",
        },
        .type_target = "sauce.Sauce",
    });
}
```

## Reference

From [`src/widget/hover_card.zig`](../../src/widget/hover_card.zig).

```zig
pub const HoverCard = struct {
    symbol: []const u8 = "",
    kind_badge: []const u8 = "fn",
    signature: []const u8 = "",
    doc_lines: []const []const u8 = &.{},
    type_target: []const u8 = "",
    scroll: usize = 0,
    goto_type_requested: bool = false,
    show_footer: bool = true,
    borders: BorderSet = .rounded,
    empty_text: []const u8 = "No hover information",
    focused: bool = true,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    title_style: Style = Style.default.withBold(),
    kind_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    sig_info_style: Style = Style.default.withFg(.cyan).withBold(),
    type_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    hint_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeGotoType(self: *HoverCard) bool;

    pub fn handleKey(self: *HoverCard, key: Key) bool;

    pub fn handleMouse(self: *HoverCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HoverCard, area: Rect, buf: *Buffer) void;
};
```
