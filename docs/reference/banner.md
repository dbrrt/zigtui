# Banner

`Banner`: a full-width top announcement or maintenance strip with a level
marker, optional action button, and dismiss control.

![Banner](../screenshots/banner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBanner(s: *Stage) !void {
    const banner = try s.on(s.at(0, 0, s.area.width, 1), zui.Banner{
        .title = "Prep window",
        .message = "Delivery queue paused for dinner stock",
        .action_label = "Resume",
        .level = .warning,
    });
    if (banner.is_open) {
        s.text(0, 2, "18 tables seated · broth kettle at 91°C");
    } else {
        s.text(0, 0, "Banner dismissed · taking online orders");
    }
}
```

## Reference

From [`src/widget/banner.zig`](../../src/widget/banner.zig).

```zig
pub const Banner = struct {
    title: []const u8 = "",
    message: []const u8 = "",
    action_label: []const u8 = "",
    level: Level = .info,
    dismissible: bool = true,
    is_open: bool = true,
    request: ?BannerRequest = null,
    focused: bool = false,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    button_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Rows occupied by the banner (`1` while open, `0` once dismissed).
    pub fn height(self: Banner) u16;

    /// Pending `.action` or `.dismiss` request, once.
    pub fn takeRequest(self: *Banner) ?BannerRequest;

    /// Enter or Space triggers the action (or dismisses if none); Escape or `x`
    /// dismisses when `dismissible`.
    pub fn handleKey(self: *Banner, key: Key) bool;

    /// Left-clicking the action button or `[×]` fires the matching request.
    pub fn handleMouse(self: *Banner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Banner, area: Rect, buf: *Buffer) void;
};

pub const BannerRequest = enum { action, dismiss };
```
