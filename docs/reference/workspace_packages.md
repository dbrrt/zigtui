# WorkspacePackages

`WorkspacePackages`: monorepo member packages table showing local path,
version, private flag, and reverse-dependent count.

![WorkspacePackages](../screenshots/workspace_packages.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWorkspacePackages(s: *Stage) !void {
    try s.widget(zui.code.WorkspacePackages{
        .title = "Workspace Packages",
        .selected = 0,
        .members = &.{
            .{ .name = "pantry-core", .path = "pkgs/core", .version = "1.2.0", .rev_deps = 9 },
            .{ .name = "sauce-math", .path = "pkgs/sauce", .version = "0.7.1", .rev_deps = 4 },
            .{ .name = "bistro-cli", .path = "apps/bistro", .version = "0.4.0", .private = true, .rev_deps = 0 },
            .{ .name = "sommelier", .path = "apps/wine", .version = "0.2.3", .private = true, .rev_deps = 1 },
        },
    });
}
```

## Reference

From [`src/widget/workspace_packages.zig`](../../src/widget/workspace_packages.zig).

```zig
pub const WorkspacePackages = struct {
    title: []const u8 = "Workspace Packages",
    members: []const WorkspaceMember = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_paths: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No workspace members",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pub_success_style: Style = Style.default.withFg(.green).withBold(),
    priv_warning_style: Style = Style.default.withFg(.yellow),
    path_info_style: Style = Style.default.withFg(.cyan),
    dep_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn publishableCount(self: WorkspacePackages) usize;

    pub fn takeOpen(self: *WorkspacePackages) ?usize;

    pub fn handleKey(self: *WorkspacePackages, key: Key) bool;

    pub fn handleMouse(self: *WorkspacePackages, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WorkspacePackages, area: Rect, buf: *Buffer) void;
};

pub const WorkspaceMember = struct {
    name: []const u8,
    path: []const u8,
    version: []const u8 = "0.1.0",
    private: bool = false,
    rev_deps: u16 = 0,
};
```
