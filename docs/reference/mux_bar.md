# MuxBar

`MuxBar`: terminal multiplexer session and window bar with zoom, bell,
activity, last-window, and prefix-key indicators.

![MuxBar](../screenshots/mux_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMuxBar(s: *Stage) !void {
    try s.widget(zui.sys.MuxBar{
        .session = "kitchen",
        .active = 1,
        .host = "pos-01",
        .clock = "19:42",
        .windows = &.{
            .{ .index = 0, .name = "orders", .last = true },
            .{ .index = 1, .name = "kds", .zoomed = true },
            .{ .index = 2, .name = "printer", .bell = true },
            .{ .index = 3, .name = "stock", .activity = true },
        },
    });
}
```

## Reference

From [`src/widget/mux_bar.zig`](../../src/widget/mux_bar.zig).

```zig
pub const MuxBar = struct {
    session: []const u8 = "main",
    windows: []const MuxWindow = &.{},
    active: usize = 0,
    prefix_active: bool = false,
    prefix_label: []const u8 = "^B",
    host: []const u8 = "",
    clock: []const u8 = "",
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    session_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    prefix_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bell_danger_style: Style = Style.default.withFg(.red).withBold(),
    activity_info_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Window index activated with Enter or double-click, once.
    pub fn takePicked(self: *MuxBar) ?usize;

    /// Left/Right (or `p`/`n`) switches windows; `0`..`9` jumps by window index.
    pub fn handleKey(self: *MuxBar, key: Key) bool;

    pub fn handleMouse(self: *MuxBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MuxBar, area: Rect, buf: *Buffer) void;
};

pub const MuxWindow = struct {
    index: u16 = 0,
    name: []const u8,
    zoomed: bool = false,
    bell: bool = false,
    activity: bool = false,
    last: bool = false,
};
```
