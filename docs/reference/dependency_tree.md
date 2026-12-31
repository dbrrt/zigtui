# DependencyTree

`DependencyTree`: transitive package dependency tree flagging duplicate
versions, optional features, and overridden local paths.

![DependencyTree](../screenshots/dependency_tree.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDependencyTree(s: *Stage) !void {
    try s.widget(zui.code.DependencyTree{
        .title = "Dependency Tree",
        .selected = 2,
        .nodes = &.{
            .{ .name = "bistro-app", .version = "1.4.0", .depth = 0, .features = "tui,tls" },
            .{ .name = "pantry-io", .version = "0.8.2", .depth = 1, .path_override = "../pantry" },
            .{ .name = "spice-hash", .version = "0.3.1", .depth = 2, .duplicate = true, .features = "simd" },
            .{ .name = "umami-fmt", .version = "0.5.0", .depth = 1, .optional = true, .features = "utf8" },
        },
    });
}
```

## Reference

From [`src/widget/dependency_tree.zig`](../../src/widget/dependency_tree.zig).

```zig
pub const DependencyTree = struct {
    title: []const u8 = "Dependency Tree",
    nodes: []const DepNode = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_features: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No package dependencies",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pkg_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ver_info_style: Style = Style.default.withFg(.blue),
    dup_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    override_success_style: Style = Style.default.withFg(.green),
    feat_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn duplicateCount(self: DependencyTree) usize;

    pub fn takeInspect(self: *DependencyTree) ?usize;

    pub fn handleKey(self: *DependencyTree, key: Key) bool;

    pub fn handleMouse(self: *DependencyTree, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DependencyTree, area: Rect, buf: *Buffer) void;
};

pub const DepNode = struct {
    name: []const u8,
    version: []const u8,
    depth: u8 = 0,
    features: []const u8 = "",
    duplicate: bool = false,
    optional: bool = false,
    path_override: []const u8 = "",
};
```
