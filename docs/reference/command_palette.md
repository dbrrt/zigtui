# CommandPalette

`CommandPalette`: every action of an app, found by a few letters.

```zig
var storage: [64]zui.Command = undefined;
palette.commands = keymap.commands(&storage);
```

![CommandPalette](../screenshots/command_palette.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCommandPalette(s: *Stage) !void {
    const palette = try s.keep(@as(zui.CommandPalette, .{ .commands = &.{
        .{ .id = 0, .name = "Open file", .key = "ctrl+o", .group = "File" },
        .{ .id = 1, .name = "Open folder", .group = "File" },
        .{ .id = 2, .name = "Toggle focus mode", .key = "f11", .group = "View" },
        .{ .id = 3, .name = "Close all", .group = "File" },
        .{ .id = 4, .name = "Reopen first tab", .group = "View" },
    }, .max_rows = 5 }));
    if (s.first) {
        palette.open();
        for ("opf") |c| _ = palette.handleKey(.{ .code = .{ .char = c } }, s.area);
    }
    try s.show(palette, s.area);
}
```

## Reference

From [`src/widget/command_palette.zig`](../../src/widget/command_palette.zig).

```zig
pub const CommandPalette = struct {
    commands: []const Command = &.{},
    is_open: bool = false,
    query: Filter = .{},
    /// Counted from the best match.
    selected: usize = 0,
    offset: usize = 0,
    chosen: ?usize = null,
    placeholder: []const u8 = "Type a command",
    max_rows: u16 = 10,
    max_width: u16 = 60,
    borders: block.BorderSet = .rounded,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    match_style: Style = Style.default.withBold().withUnderline(),
    placeholder_style: Style = Style.default.withDim(),
    key_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// More than this are not looked at.
    pub const max_commands = 256;

    pub fn open(self: *CommandPalette) void;

    /// The `id` of the command that was chosen, once.
    pub fn takeChosen(self: *CommandPalette) ?usize;

    /// Where it goes, in the upper part of the screen.
    pub fn place(self: *const CommandPalette, screen: Rect) Rect;

    /// Letters search, Up and Down move, Enter chooses and Escape closes.
    /// Takes every key while it is open. `screen` is the area given to
    /// `render`.
    pub fn handleKey(self: *CommandPalette, key: Key, screen: Rect) bool;

    /// A left press chooses, or closes when it is elsewhere. The wheel
    /// scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *CommandPalette, event: MouseEvent, screen: Rect) bool;

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const CommandPalette, screen: Rect) ?geometry.Position;

    pub fn render(self: CommandPalette, screen: Rect, buf: *Buffer) void;
};

pub const Command = struct {
    /// What `takeChosen` returns.
    id: usize,
    name: []const u8,
    /// The key that does the same.
    key: []const u8 = "",
    group: []const u8 = "",
};
```
