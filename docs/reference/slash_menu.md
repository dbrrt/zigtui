# SlashMenu

`SlashMenu`: a completion popup for `/commands` and `@mentions` typed in a
prompt composer.

![SlashMenu](../screenshots/slash_menu.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSlashMenu(s: *Stage) !void {
    try s.widget(zui.ai.SlashMenu{
        .query = "/",
        .items = &.{
            .{ .name = "compact", .description = "Summarize older turns" },
            .{ .name = "model", .args = "<name>", .description = "Switch active model" },
            .{ .name = "patch", .args = "[path]", .description = "Review proposed edits" },
            .{ .name = "test", .description = "Run zig build test" },
            .{ .name = "orders.zig", .prefix = '@', .description = "Attach file" },
        },
    });
}
```

## Reference

From [`src/widget/slash_menu.zig`](../../src/widget/slash_menu.zig).

```zig
pub const SlashMenu = struct {
    items: []const SlashItem = &.{},
    /// Text after the trigger, or including the trigger (`"/co"` or `"co"`).
    query: []const u8 = "",
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    is_open: bool = true,
    focused: bool = true,
    max_rows: u16 = 6,
    borders: BorderSet = .rounded,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan).withBold(),
    description_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Index into `items` of the command chosen by the user, once.
    pub fn takePicked(self: *SlashMenu) ?usize;

    pub fn matchCount(self: SlashMenu) usize;

    /// Preferred height, including borders.
    pub fn height(self: SlashMenu) u16;

    /// Up/Down navigate, Enter/Tab accept, Escape closes.
    pub fn handleKey(self: *SlashMenu, key: Key, area: Rect) bool;

    /// Clicking an entry chooses it; the wheel scrolls.
    pub fn handleMouse(self: *SlashMenu, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SlashMenu, area: Rect, buf: *Buffer) void;
};

pub const SlashItem = struct {
    name: []const u8,
    /// Optional argument hint such as `<path>` or `[model]`.
    args: []const u8 = "",
    description: []const u8 = "",
    /// Leading trigger character (`/` or `@`).
    prefix: u8 = '/',
};

pub const max_matches = 64;
```
