# DiskUsage

`DiskUsage`: what takes the space in a folder, the application steps into
the folders and marks what is to go.

![DiskUsage](../screenshots/disk_usage.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDiskUsage(s: *Stage) !void {
    const marked = try s.once([_]bool{ false, false, true, false, false });
    try s.widget(zui.sys.DiskUsage{
        .path = "~/restaurant",
        .marked = marked,
        .selected = 1,
        .entries = &.{
            .{ .name = "photos", .bytes = 8_400_000_000, .is_folder = true, .files = 3120 },
            .{ .name = "cameras", .bytes = 5_100_000_000, .is_folder = true, .files = 412 },
            .{ .name = "backup-2024.tar", .bytes = 2_600_000_000 },
            .{ .name = "receipts", .bytes = 310_000_000, .is_folder = true, .files = 48_200 },
            .{ .name = "orders.db", .bytes = 92_000_000 },
        },
    });
}
```

## Reference

From [`src/widget/disk_usage.zig`](../../src/widget/disk_usage.zig).

```zig
pub const DiskUsage = struct {
    /// The folder that is shown.
    path: []const u8 = "",
    /// The largest first.
    entries: []const DiskEntry = &.{},
    /// What is marked. Space turns them on and off.
    marked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    folder_style: Style = Style.default.withFg(.blue),
    bar_style: Style = Style.default.withFg(.cyan),
    marked_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, up };

    pub fn takeRequest(self: *DiskUsage) ?Request;

    /// What the marked entries take together.
    pub fn markedBytes(self: DiskUsage) u64;

    /// Enter and the right key open a folder, the left key and Backspace go
    /// up, and Space marks.
    pub fn handleKey(self: *DiskUsage, key: Key, area: Rect) bool;

    /// A click selects, a double click opens a folder, and the wheel scrolls.
    pub fn handleMouse(self: *DiskUsage, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DiskUsage, area: Rect, buf: *Buffer) void;
};

pub const DiskEntry = struct {
    name: []const u8,
    bytes: u64 = 0,
    is_folder: bool = false,
    /// Files in the folder.
    files: ?u64 = null,
};
```
