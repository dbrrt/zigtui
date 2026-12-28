# Tabs

`Tabs`: a single-line row of selectable titles.

![Tabs](../screenshots/tabs.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTabs(s: *Stage) !void {
    try s.widget(zui.Tabs{
        .titles = &.{ "Menu", "Stock", "Order", "Stats" },
        .badges = &.{ "", "", "3" },
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/tabs.zig`](../../src/widget/tabs.zig).

```zig
pub const Tabs = struct {
    titles: []const []const u8,
    /// Short text after each title, such as a count. May be shorter than
    /// `titles`, and empty entries are left out.
    badges: []const []const u8 = &.{},
    selected: usize = 0,
    /// First tab shown. `scrollToSelected` moves it.
    offset: usize = 0,
    /// Whether `handleKey` reacts.
    focused: bool = true,
    style: Style = .{},
    selected_style: Style = Style.default.withBold().withReverse(),
    badge_style: Style = Style.default.withDim(),
    divider: []const u8 = "│",
    /// Padding rendered on each side of every title.
    padding: u16 = 1,
    /// Arrows at the ends when there are more tabs that way.
    overflow: bool = false,
    /// A cross on every tab. A press on it sets `closed`.
    closable: bool = false,
    /// Let tabs be dragged to another place. That sets `moved`.
    movable: bool = false,
    /// The tab whose cross was pressed. Remove it and set this to null.
    closed: ?usize = null,
    /// A tab was dragged over another. Apply it with `viewport.moveItem`
    /// and set this to null.
    moved: ?Move = null,
    dragging: ?usize = null,

    pub const Move = struct { from: usize, to: usize };

    pub fn render(self: Tabs, area: Rect, buf: *Buffer) void;

    /// Adjusts `offset` so the selected tab is visible in `area`. Call it
    /// before rendering when `overflow` is on.
    pub fn scrollToSelected(self: *Tabs, area: Rect) void;

    /// Left and Right go to the next tab, and round at the ends. Home and
    /// End go to the first and last. Returns whether the key was consumed.
    pub fn handleKey(self: *Tabs, key: Key) bool;

    /// A left press selects the tab under it, and the wheel scrolls when
    /// `overflow` is on. Returns whether the event was consumed. `area` is
    /// the one passed to `render`.
    pub fn handleMouse(self: *Tabs, event: MouseEvent, area: Rect) bool;

    /// Advances to the next tab, wrapping around to the first.
    pub fn selectNext(self: *Tabs) void;

    /// Steps back one tab, wrapping around to the last.
    pub fn selectPrevious(self: *Tabs) void;
};
```
