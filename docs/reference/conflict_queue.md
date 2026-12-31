# ConflictQueue

`ConflictQueue`: unmerged paths list showing conflict kind (`both modified`,
`deleted by us`, `both added`), hunk progress, and resolution state.

![ConflictQueue](../screenshots/conflict_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConflictQueue(s: *Stage) !void {
    try s.widget(zui.git.ConflictQueue{
        .title = "Merge Conflicts",
        .files = &.{
            .{ .path = "src/hollandaise.zig", .kind = .both_modified, .resolved_hunks = 1, .total_hunks = 3 },
            .{ .path = "src/saffron_glaze.zig", .kind = .both_added, .resolved_hunks = 0, .total_hunks = 2 },
            .{ .path = "src/old_gravy.zig", .kind = .deleted_by_us, .resolved_hunks = 1, .total_hunks = 1, .resolved = true },
            .{ .path = "recipes/tasting.toml", .kind = .both_modified, .resolved_hunks = 2, .total_hunks = 2, .resolved = true },
        },
    });
}
```

## Reference

From [`src/widget/conflict_queue.zig`](../../src/widget/conflict_queue.zig).

```zig
pub const ConflictQueue = struct {
    title: []const u8 = "Merge Conflicts",
    files: []const ConflictFileEntry = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_kind: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No unmerged paths",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    resolved_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_warning_style: Style = Style.default.withFg(.yellow),
    prog_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn unresolvedCount(self: ConflictQueue) usize;

    pub fn takeOpen(self: *ConflictQueue) ?usize;

    pub fn kindLabel(k: ConflictKind) []const u8;

    pub fn handleKey(self: *ConflictQueue, key: Key) bool;

    pub fn handleMouse(self: *ConflictQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConflictQueue, area: Rect, buf: *Buffer) void;
};

pub const ConflictKind = enum {
    both_modified,
    deleted_by_us,
    deleted_by_them,
    both_added,
};

pub const ConflictFileEntry = struct {
    path: []const u8,
    kind: ConflictKind = .both_modified,
    resolved_hunks: u16 = 0,
    total_hunks: u16 = 1,
    resolved: bool = false,
};
```
