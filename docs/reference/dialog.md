# Dialog

`Clear` and `Dialog`: drawing on top of an already-composed frame.

Widgets draw in call order, so an overlay is just something rendered
last. `Clear` wipes whatever is underneath so the popup does not show
through; `geometry.centered` gives you the rectangle to put it in.

![Dialog](../screenshots/dialog.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDialog(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho\nWine\nTea\nCoffee" });
    try s.widget(zui.Clear{ .dim = true });
    _ = try s.on(zui.centered(s.area, 32, 7), zui.Dialog{
        .title = " Quit ",
        .message = "Leave without ordering?",
        .buttons = &.{ "Yes", "No" },
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/overlay.zig`](../../src/widget/overlay.zig).

```zig
/// A modal box: a cleared, bordered panel with a message and a row of
/// buttons. Render it last, over the rest of the frame.
pub const Dialog = struct {
    title: []const u8 = "",
    message: []const u8 = "",
    buttons: []const []const u8 = &.{"OK"},
    selected: usize = 0,
    borders: BorderSet = .double,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    message_style: Style = .{},
    button_style: Style = .{},
    selected_button_style: Style = Style.default.withReverse(),
    /// Wrap the message to the dialog's width.
    wrap: bool = true,
    /// Rows to keep free under the message for a widget of your own. Draw it
    /// in `bodyArea`.
    body_height: u16 = 0,
    /// First visible line of a message that is too long.
    scroll: u16 = 0,

    /// A centered area on `screen` that fits the content, at most
    /// `max_width` wide.
    pub fn place(self: Dialog, screen: Rect, max_width: u16) Rect;

    /// The rows for your own widget.
    pub fn bodyArea(self: Dialog, area: Rect) Rect;

    /// Left, Right and Tab go through the buttons. Up and Down scroll a
    /// message that is too long. Enter and Escape are for the caller.
    /// Returns whether the key was consumed. `area` is the one passed to
    /// `render`.
    pub fn handleKey(self: *Dialog, key: Key, area: Rect) bool;

    pub fn selectNext(self: *Dialog) void;

    pub fn selectPrevious(self: *Dialog) void;

    /// The label of the selected button, for acting on Enter.
    pub fn selectedButton(self: Dialog) ?[]const u8;

    pub fn render(self: Dialog, area: Rect, buf: *Buffer) void;

    /// Selects the button the left button was released on and returns
    /// true. Treat that like Enter: act on `selectedButton`. `area` is the
    /// one passed to `render`.
    pub fn handleMouse(self: *Dialog, event: MouseEvent, area: Rect) bool;
};
```
