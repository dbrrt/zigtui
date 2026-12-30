# OutlineView

`OutlineView`: document heading tree with depth bars, section line sizes,
and an active-section indicator.

![OutlineView](../screenshots/outline_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOutlineView(s: *Stage) !void {
    try s.widget(zui.OutlineView{
        .selected = 1,
        .headings = &.{
            .{ .title = "Service Manual", .level = 1, .line = 1, .lines_count = 14 },
            .{ .title = "Broth Station", .level = 2, .line = 15, .lines_count = 32, .active = true },
            .{ .title = "Tare Ratios", .level = 3, .line = 47, .lines_count = 18 },
            .{ .title = "Noodle Boil", .level = 3, .line = 65, .lines_count = 21 },
            .{ .title = "Closing Checks", .level = 2, .line = 86, .lines_count = 26 },
        },
    });
}
```

## Reference

From [`src/widget/outline_view.zig`](../../src/widget/outline_view.zig).

```zig
pub const OutlineView = struct {
    headings: []const OutlineHeading = &.{},
    show_lines: bool = true,
    show_sizes: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No headings",
    focused: bool = true,
    style: Style = .{},
    top_heading_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    guide_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Heading index jumped to with Enter or double-click, once.
    pub fn takePicked(self: *OutlineView) ?usize;

    pub fn handleKey(self: *OutlineView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *OutlineView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: OutlineView, area: Rect, buf: *Buffer) void;
};

pub const OutlineHeading = struct {
    title: []const u8,
    /// Heading level (`1` for `#`, `2` for `##`, etc.).
    level: u8 = 1,
    line: u32 = 1,
    lines_count: u32 = 0,
    active: bool = false,
};
```
