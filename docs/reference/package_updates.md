# PackageUpdates

`PackageUpdates`: newer versions of what is installed, how big the step
is, and which of them to take.

![PackageUpdates](../screenshots/package_updates.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPackageUpdates(s: *Stage) !void {
    const checked = try s.once([_]bool{ true, true, false, true, false });
    try s.widget(zui.sys.PackageUpdates{
        .checked = checked,
        .selected = 2,
        .updates = &.{
            .{ .name = "openssl", .installed = "3.4.0", .available = "3.4.1", .is_security = true, .bytes = 3_100_000 },
            .{ .name = "sqlite", .installed = "3.47", .available = "3.49", .kind = .minor, .bytes = 1_900_000 },
            .{ .name = "postgres", .installed = "16.6", .available = "17.4", .kind = .major, .bytes = 48_000_000, .note = "needs a dump" },
            .{ .name = "curl", .installed = "8.11", .available = "8.12", .kind = .minor, .is_security = true, .bytes = 740_000 },
            .{ .name = "tmux", .installed = "3.5", .available = "3.5a", .bytes = 390_000 },
        },
    });
}
```

## Reference

From [`src/widget/package_updates.zig`](../../src/widget/package_updates.zig).

```zig
pub const PackageUpdates = struct {
    updates: []const PackageUpdate = &.{},
    /// Which ones to take. Space turns them on and off.
    checked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Enter asked to install what is checked.
    confirmed: bool = false,
    focused: bool = true,
    style: Style = .{},
    patch_style: Style = Style.default.withFg(.green),
    minor_style: Style = Style.default.withFg(.blue),
    major_style: Style = Style.default.withFg(.yellow),
    security_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeConfirmed(self: *PackageUpdates) bool;

    /// How many are checked.
    pub fn count(self: PackageUpdates) usize;

    /// Space checks one, `a` all or none, and `s` those that close a hole.
    pub fn handleKey(self: *PackageUpdates, key: Key, area: Rect) bool;

    /// A click selects, one on the box checks, and the wheel scrolls.
    pub fn handleMouse(self: *PackageUpdates, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PackageUpdates, area: Rect, buf: *Buffer) void;
};

pub const PackageUpdate = struct {
    name: []const u8,
    installed: []const u8 = "",
    available: []const u8 = "",
    kind: enum { patch, minor, major } = .patch,
    /// It closes a hole.
    is_security: bool = false,
    bytes: u64 = 0,
    note: []const u8 = "",
};
```
