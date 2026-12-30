# ShortcutBar

`ShortcutBar`: a bottom function-key or chord strip (`F1 Help  F2 Ticket`)
that activates items by keyboard or mouse click.

![ShortcutBar](../screenshots/shortcut_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawShortcutBar(s: *Stage) !void {
    s.text(0, 0, "Table 12 · 2× Shoyu Ramen, 1× Crispy Gyoza");
    _ = try s.on(s.at(0, 1, s.area.width, 1), zui.ShortcutBar{
        .items = &.{
            .{ .key_label = "F1", .label = "Help" },
            .{ .key_label = "F2", .label = "Fire" },
            .{ .key_label = "F5", .label = "Split" },
            .{ .key_label = "F8", .label = "Comp", .enabled = false },
            .{ .key_label = "F10", .label = "Close" },
        },
    });
}
```

## Reference

From [`src/widget/shortcut_bar.zig`](../../src/widget/shortcut_bar.zig).

```zig
pub const ShortcutBar = struct {
    items: []const Shortcut = &.{},
    triggered: ?usize = null,
    gap: u16 = 2,
    style: Style = .{},
    key_style: Style = Style.default.withReverse().withBold(),
    label_style: Style = .{},
    disabled_style: Style = Style.default.withDim(),

    /// Index of the shortcut activated by key or click, once.
    pub fn takeTriggered(self: *ShortcutBar) ?usize;

    /// Triggers the first enabled shortcut matching `key`.
    pub fn handleKey(self: *ShortcutBar, key: Key) bool;

    /// Triggers an enabled shortcut when left-clicked.
    pub fn handleMouse(self: *ShortcutBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ShortcutBar, area: Rect, buf: *Buffer) void;
};

pub const Shortcut = struct {
    key_label: []const u8,
    label: []const u8,
    key: ?Key = null,
    enabled: bool = true,
};
```
