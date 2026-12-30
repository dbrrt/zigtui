# DiffStat

`DiffStat`: how much each file of a change grew and shrank, with bars on
one scale and the sum below.

![DiffStat](../screenshots/diff_stat.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDiffStat(s: *Stage) !void {
    try s.widget(zui.git.DiffStat{
        .selected = 1,
        .files = &.{
            .{ .path = "src/orders.zig", .added = 124, .removed = 31 },
            .{ .path = "src/kitchen.zig", .added = 18, .removed = 66 },
            .{ .path = "src/table_map.zig", .added = 240 },
            .{ .path = "docs/old_menu.md", .removed = 60 },
            .{ .path = "build.zig", .added = 2, .removed = 1 },
        },
    });
}
```

## Reference

From [`src/widget/diff_stat.zig`](../../src/widget/diff_stat.zig).

```zig
pub const DiffStat = struct {
    files: []const FileStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    /// Up to how many columns the bars take.
    bar_width: u16 = 20,
    show_total: bool = true,
    focused: bool = true,
    style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    total_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The file to show, once.
    pub fn takeOpened(self: *DiffStat) ?usize;

    /// The arrow and paging keys move, and Enter opens a file.
    pub fn handleKey(self: *DiffStat, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *DiffStat, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DiffStat, area: Rect, buf: *Buffer) void;
};

pub const FileStat = struct {
    path: []const u8,
    added: u32 = 0,
    removed: u32 = 0,
};
```
