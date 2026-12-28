# Select

`Select`: a dropdown. Closed it shows the current value; open it
shows a list to pick from.

The popup has to be drawn after everything else on the frame, so
rendering is split: `render` draws the field in place, and
`renderPopup` draws the open list wherever `popupArea` puts it. Call
the second one last, alongside your other overlays.

![Select](../screenshots/select.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSelect(s: *Stage) !void {
    const select = try s.keep(zui.Select{
        .options = &.{ "Window", "Terrace", "Bar", "Booth" },
        .selected = 1,
        .focused = true,
        .placeholder = "choose...",
        .searchable = true,
        .groups = &.{ "Quiet", "Quiet", "Lively", "Lively" },
    });
    if (s.first) select.openPopup();
    const field = s.at(0, 0, 22, 1);
    try s.show(select, field);
    select.renderPopup(select.popupArea(field, s.area), s.buf);
}
```

## Reference

From [`src/widget/select.zig`](../../src/widget/select.zig).

```zig
pub const Select = struct {
    options: []const []const u8,
    /// The group each option is in, one entry per option. Options of one
    /// group go next to each other.
    groups: []const []const u8 = &.{},
    /// Typing narrows down the open list.
    searchable: bool = false,
    filter: Filter = .{},
    /// Index of the committed value, or null when nothing is chosen.
    selected: ?usize = null,
    /// Row the cursor sits on while the popup is open.
    highlight: usize = 0,
    open: bool = false,
    focused: bool = false,
    placeholder: []const u8 = "(none)",
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    placeholder_style: Style = Style.default.withDim(),
    popup_style: Style = .{},
    popup_selected_style: Style = Style.default.withReverse(),
    heading_style: Style = Style.default.withBold(),
    no_match: []const u8 = "no matches",
    borders: BorderSet = .plain,
    open_indicator: []const u8 = "▴",
    closed_indicator: []const u8 = "▾",
    /// Most rows the popup will show before it scrolls.
    max_popup_height: u16 = 6,
    /// First visible row in the popup.
    offset: usize = 0,

    /// The committed value, or null.
    pub fn value(self: Select) ?[]const u8;

    /// Opens the popup with the cursor on the current value.
    pub fn openPopup(self: *Select) void;

    pub fn closePopup(self: *Select) void;

    /// Handles a key. Returns whether it was consumed.
    ///
    /// Closed: Enter, Space or Down opens the list. Open: Up/Down move,
    /// Enter commits, Escape cancels, and with `searchable` typing narrows
    /// the list down. Tab is never consumed, so it can always move focus —
    /// it closes the popup on the way out.
    pub fn handleKey(self: *Select, key: Key) bool;

    /// A left press on the field opens or closes the popup, one on an
    /// option picks it, and one anywhere else closes it. The wheel scrolls
    /// the popup. `field` is the area passed to `render`, and `popup` the
    /// one passed to `renderPopup`. Returns whether the event was consumed.
    pub fn handleMouse(self: *Select, event: MouseEvent, field: Rect, popup: Rect) bool;

    /// Draws the closed field: the current value plus an indicator.
    pub fn render(self: Select, area: Rect, buf: *Buffer) void;

    /// Where the popup should go: directly below the field when there is
    /// room, otherwise above it. Returns an empty rect when closed.
    pub fn popupArea(self: Select, field: Rect, screen: Rect) Rect;

    /// Draws the open list. Call after the rest of the frame.
    pub fn renderPopup(self: Select, area: Rect, buf: *Buffer) void;
};
```
