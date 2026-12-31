# LfsObjects

`LfsObjects`: Git LFS tracked-blobs table displaying pointer OID, hydrated
state, file lock owner, and local cache size.

![LfsObjects](../screenshots/lfs_objects.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLfsObjects(s: *Stage) !void {
    try s.widget(zui.git.LfsObjects{
        .title = "Git LFS Objects",
        .objects = &.{
            .{ .path = "assets/plating_4k.png", .oid = "7f12a8c", .hydrated = true, .lock_owner = "chef", .size_kb = 4820 },
            .{ .path = "models/aroma.bin", .oid = "b901e4d", .hydrated = false, .size_kb = 98400 },
            .{ .path = "scans/truffle_ct.raw", .oid = "3c44f10", .hydrated = true, .lock_owner = "sous", .size_kb = 16200 },
            .{ .path = "audio/sizzle_ref.wav", .oid = "e58a902", .hydrated = true, .size_kb = 3150 },
        },
    });
}
```

## Reference

From [`src/widget/lfs_objects.zig`](../../src/widget/lfs_objects.zig).

```zig
pub const LfsObjects = struct {
    title: []const u8 = "Git LFS Objects",
    objects: []const LfsBlobEntry = &.{},
    selected: usize = 0,
    pull_requested: ?usize = null,
    show_locks: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No LFS tracked objects",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hydrated_success_style: Style = Style.default.withFg(.green).withBold(),
    pointer_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    lock_danger_style: Style = Style.default.withFg(.red),
    oid_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hydratedCount(self: LfsObjects) usize;

    pub fn takePull(self: *LfsObjects) ?usize;

    pub fn handleKey(self: *LfsObjects, key: Key) bool;

    pub fn handleMouse(self: *LfsObjects, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LfsObjects, area: Rect, buf: *Buffer) void;
};

pub const LfsBlobEntry = struct {
    path: []const u8,
    oid: []const u8,
    hydrated: bool = true,
    lock_owner: []const u8 = "",
    size_kb: u32 = 0,
};
```
