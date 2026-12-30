# StagingView

`StagingView`: the files that go into the next commit and those that do
not, moved between the two by a key.

![StagingView](../screenshots/staging_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStagingView(s: *Stage) !void {
    const folded = try s.once([_]bool{ false, false });
    try s.widget(zui.git.StagingView{
        .selected = 4,
        .folded = folded,
        .staged = &.{
            .{ .path = "src/orders.zig", .added = 24, .removed = 3 },
            .{ .path = "src/soup.zig", .kind = .added, .added = 88 },
        },
        .changes = &.{
            .{ .path = "src/kitchen.zig", .added = 5, .removed = 41 },
            .{ .path = "src/menu.zig", .kind = .conflicted, .added = 2, .removed = 2 },
            .{ .path = "docs/old_menu.md", .kind = .deleted, .removed = 60 },
            .{ .path = "notes.txt", .kind = .untracked },
        },
    });
}
```

## Reference

From [`src/widget/staging_view.zig`](../../src/widget/staging_view.zig).

```zig
pub const StagingView = struct {
    staged: []const ChangedFile = &.{},
    changes: []const ChangedFile = &.{},
    /// Whether the two groups are folded, in memory of the caller. Without it
    /// they do not fold.
    folded: []bool = &.{},
    /// Counted in rows, with the two headings.
    selected: usize = 0,
    offset: usize = 0,
    request: ?StagingRequest = null,
    focused: bool = true,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    path_style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    kind_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    /// What was asked for, once. The caller changes the lists.
    pub fn takeRequest(self: *StagingView) ?StagingRequest;

    /// Space moves a file to the other group, or all of them on a heading.
    /// Enter opens a file, and Left and Right fold.
    pub fn handleKey(self: *StagingView, key: Key, area: Rect) bool;

    /// A click selects, or folds on a heading, and the wheel scrolls. A
    /// double click moves the file to the other group.
    pub fn handleMouse(self: *StagingView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StagingView, area: Rect, buf: *Buffer) void;
};

pub const ChangedFile = struct {
    path: []const u8,
    kind: Kind = .modified,
    added: u32 = 0,
    removed: u32 = 0,

    pub const Kind = enum {
        modified,
        added,
        deleted,
        renamed,
        untracked,
        conflicted,
    };
};

/// What to do, with an index into `staged` or `changes`. Null is all of them.
pub const StagingRequest = union(enum) {
    stage: ?usize,
    unstage: ?usize,
    open_staged: usize,
    open_change: usize,
};
```
