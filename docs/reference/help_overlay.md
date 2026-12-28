# HelpOverlay

`HelpOverlay`: every key of an app, in groups.

```zig
var storage: [64]zui.HelpItem = undefined;
help.items = keymap.help(&storage);
```

![HelpOverlay](../screenshots/help_overlay.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHelpOverlay(s: *Stage) !void {
    try s.widget(zui.HelpOverlay{ .is_open = true, .column_width = 28, .key_width = 13, .items = &.{
        .{ .keys = &.{ "q", "ctrl+c" }, .description = "Quit", .group = "App" },
        .{ .keys = &.{"?"}, .description = "This help", .group = "App" },
        .{ .keys = &.{ "up", "k" }, .description = "Previous", .group = "List" },
        .{ .keys = &.{ "down", "j" }, .description = "Next", .group = "List" },
        .{ .keys = &.{"/"}, .description = "Search", .group = "List" },
        .{ .keys = &.{"enter"}, .description = "Open", .group = "Order" },
        .{ .keys = &.{"ctrl+p"}, .description = "Print", .group = "Order" },
    } });
}
```

## Reference

From [`src/widget/help_overlay.zig`](../../src/widget/help_overlay.zig).

```zig
pub const HelpOverlay = struct {
    items: []const HelpItem = &.{},
    is_open: bool = false,
    title: []const u8 = " Keys ",
    /// First row shown, when not all fit.
    offset: usize = 0,
    /// As many columns of this width as fit are used.
    column_width: u16 = 34,
    key_width: u16 = 14,
    borders: block.BorderSet = .rounded,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),

    pub fn open(self: *HelpOverlay) void;

    /// Arrows and paging scroll, and Escape, Enter, q and ? close it. Takes
    /// every key while it is open. `screen` is the area given to `render`.
    pub fn handleKey(self: *HelpOverlay, key: Key, screen: Rect) bool;

    /// The wheel scrolls and a left press closes it. Returns whether the
    /// event was consumed.
    pub fn handleMouse(self: *HelpOverlay, event: MouseEvent, screen: Rect) bool;

    pub fn render(self: HelpOverlay, screen: Rect, buf: *Buffer) void;
};

pub const HelpItem = struct {
    keys: []const []const u8,
    description: []const u8,
    group: []const u8 = "",
};
```
