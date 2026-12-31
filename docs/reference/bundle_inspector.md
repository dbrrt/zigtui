# BundleInspector

`BundleInspector`: offline `.bundle` archive card listing prerequisite
commits, contained refs, and pack byte size.

![BundleInspector](../screenshots/bundle_inspector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBundleInspector(s: *Stage) !void {
    try s.widget(zui.git.BundleInspector{
        .bundle_path = "bistro-v1.4.bundle",
        .format_version = "v3",
        .pack_size_kb = 1480,
        .prereq_base = "a81c4e9 (tag/v1.3.0)",
        .refs = &.{
            .{ .ref_name = "refs/heads/main", .oid = "94e0c81" },
            .{ .ref_name = "refs/heads/release-1.4", .oid = "3b72f5d" },
            .{ .ref_name = "refs/tags/v1.4.0", .oid = "e6a04c9" },
        },
    });
}
```

## Reference

From [`src/widget/bundle_inspector.zig`](../../src/widget/bundle_inspector.zig).

```zig
pub const BundleInspector = struct {
    bundle_path: []const u8 = "release.bundle",
    format_version: []const u8 = "v3",
    pack_size_kb: u32 = 0,
    prereq_base: []const u8 = "",
    refs: []const BundleRefEntry = &.{},
    selected: usize = 0,
    unbundle_requested: ?usize = null,
    show_prerequisites: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Empty bundle archive",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ref_success_style: Style = Style.default.withFg(.green).withBold(),
    prereq_warning_style: Style = Style.default.withFg(.yellow),
    oid_info_style: Style = Style.default.withFg(.cyan),
    size_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeUnbundle(self: *BundleInspector) ?usize;

    pub fn handleKey(self: *BundleInspector, key: Key) bool;

    pub fn handleMouse(self: *BundleInspector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BundleInspector, area: Rect, buf: *Buffer) void;
};

pub const BundleRefEntry = struct {
    ref_name: []const u8,
    oid: []const u8,
};
```
