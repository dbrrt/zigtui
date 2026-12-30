# MountList

`MountList`: mounted file systems with how full each is and whether it is
read-only.

![MountList](../screenshots/mount_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMountList(s: *Stage) !void {
    try s.widget(zui.sys.MountList{
        .selected = 2,
        .mounts = &.{
            .{ .mount = "/", .fs_type = "apfs", .device = "disk3s1", .used_bytes = 68_000_000_000, .total_bytes = 250_000_000_000 },
            .{ .mount = "/var/orders", .fs_type = "ext4", .device = "nvme0n1p2", .used_bytes = 410_000_000_000, .total_bytes = 500_000_000_000 },
            .{ .mount = "/mnt/cameras", .fs_type = "xfs", .device = "sda1", .used_bytes = 1_840_000_000_000, .total_bytes = 2_000_000_000_000 },
            .{ .mount = "/mnt/recipes", .fs_type = "nfs", .device = "nas:/recipes", .used_bytes = 12_000_000_000, .total_bytes = 80_000_000_000, .read_only = true },
        },
    });
}
```

## Reference

From [`src/widget/mount_list.zig`](../../src/widget/mount_list.zig).

```zig
pub const MountList = struct {
    mounts: []const MountPoint = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// Fullness from which a mount is marked with `!`.
    warn_percent: u8 = 85,
    bar_width: u16 = 8,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, unmount: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *MountList) ?Request;

    /// Enter opens a mount point, and `u` asks to unmount it.
    pub fn handleKey(self: *MountList, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *MountList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MountList, area: Rect, buf: *Buffer) void;
};

pub const MountPoint = struct {
    mount: []const u8,
    device: []const u8 = "",
    fs_type: []const u8 = "",
    used_bytes: u64 = 0,
    total_bytes: u64 = 0,
    read_only: bool = false,
};
```
