# ActivityBar

`ActivityBar`: vertical workbench icon strip that switches primary sidebar
views (Explorer, Search, Source Control, Debug, Extensions) with badge
counts and click-to-collapse sidebar toggle.

![ActivityBar](../screenshots/activity_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawActivityBar(s: *Stage) !void {
    try s.widget(zui.code.ActivityBar{
        .active = 0,
        .show_labels = true,
        .items = &.{
            .{ .id = "explorer", .icon = "❐", .label = "Explorer" },
            .{ .id = "search", .icon = "⌕", .label = "Search" },
            .{ .id = "scm", .icon = "⌥", .label = "Source", .badge = 3 },
            .{ .id = "debug", .icon = "▶", .label = "Debug" },
            .{ .id = "ext", .icon = "⊞", .label = "Extensions", .badge = 2 },
            .{ .id = "accounts", .icon = "◎", .label = "Accounts", .bottom = true },
            .{ .id = "settings", .icon = "⚙", .label = "Settings", .bottom = true },
        },
    });
}
```

## Reference

From [`src/widget/activity_bar.zig`](../../src/widget/activity_bar.zig).

```zig
pub const ActivityBar = struct {
    items: []const ActivityItem = &.{},
    active: usize = 0,
    /// Whether the companion primary sidebar is currently visible.
    sidebar_open: bool = true,
    show_labels: bool = false,
    show_badges: bool = true,
    /// Leave this many cells blank for every icon when the bar has room, to
    /// put an image there. See `imageArea`.
    image_size: ?Size = null,
    request: ?ActivityRequest = null,
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withFg(.bright_cyan).withBg(.rgbOf(34, 48, 62)).withBold(),
    indicator_style: Style = Style.default.withFg(.bright_cyan).withBg(.rgbOf(34, 48, 62)).withBold(),
    inactive_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.black).withBg(.cyan).withBold(),
    disabled_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// Returns the pending selection or sidebar toggle request, once.
    pub fn takeRequest(self: *ActivityBar) ?ActivityRequest;

    /// Total unread/pending badge count across enabled items.
    pub fn totalBadges(self: ActivityBar) u32;

    /// Where the image of an item goes, or null when the bar draws its
    /// `icon` instead.
    pub fn imageArea(self: ActivityBar, index: usize, area: Rect) ?Rect;

    pub fn handleKey(self: *ActivityBar, key: Key) bool;

    pub fn handleMouse(self: *ActivityBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ActivityBar, area: Rect, buf: *Buffer) void;
};

pub const ActivityAction = enum {
    select,
    toggle_sidebar,
};

pub const ActivityRequest = struct {
    action: ActivityAction,
    index: usize,
};

pub const ActivityItem = struct {
    id: []const u8,
    icon: []const u8 = "",
    /// `4×2` cell icon drawn when images are off and the bar has room,
    /// falling back to `icon` (or `tile.glyph()`) when compact.
    tile: ?Icon = null,
    label: []const u8 = "",
    badge: u32 = 0,
    badge_text: []const u8 = "",
    /// Pin to the bottom of the bar (e.g. Accounts, Settings).
    bottom: bool = false,
    disabled: bool = false,
};
```
