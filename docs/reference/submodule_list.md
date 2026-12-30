# SubmoduleList

`SubmoduleList`: Git submodules with their pinned commit, tracked branch,
working-tree sync state, and keys to initialize or update them.

![SubmoduleList](../screenshots/submodule_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSubmoduleList(s: *Stage) !void {
    try s.widget(zui.git.SubmoduleList{
        .selected = 1,
        .submodules = &.{
            .{ .path = "vendor/tree-sitter", .branch = "v0.22", .hash = "8f3a1c2", .state = .synced },
            .{ .path = "themes/kanagawa", .branch = "main", .hash = "41d9e0b", .state = .dirty },
            .{ .path = "drivers/pos-thermal", .branch = "main", .hash = "c09e44a", .state = .ahead },
            .{ .path = "grammars/zig", .state = .uninitialized },
        },
    });
}
```

## Reference

From [`src/widget/submodule_list.zig`](../../src/widget/submodule_list.zig).

```zig
pub const SubmoduleList = struct {
    submodules: []const Submodule = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No submodules",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    ahead_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    hash_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, update: usize, init: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *SubmoduleList) ?Request;

    /// Enter opens a submodule, `u` updates it, and `i` initializes an
    /// uninitialized one.
    pub fn handleKey(self: *SubmoduleList, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *SubmoduleList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SubmoduleList, area: Rect, buf: *Buffer) void;
};

pub const Submodule = struct {
    path: []const u8,
    branch: []const u8 = "",
    hash: []const u8 = "",
    state: enum { synced, ahead, behind, dirty, uninitialized } = .synced,
};
```
