# ReflogView

`ReflogView`: Git `HEAD@{n}` reflog movements with commit hash, action
kind, age, and keys to inspect or restore an earlier tip.

![ReflogView](../screenshots/reflog_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReflogView(s: *Stage) !void {
    try s.widget(zui.git.ReflogView{
        .selected = 0,
        .entries = &.{
            .{ .index = 0, .hash = "9c4e1a2", .action = .commit, .message = "add winter ramen specials", .age_ms = 180_000 },
            .{ .index = 1, .hash = "4b7d0f8", .action = .rebase, .message = "finish onto origin/main", .age_ms = 1_500_000 },
            .{ .index = 2, .hash = "e12a903", .action = .checkout, .message = "moving from main to winter", .age_ms = 7_200_000 },
            .{ .index = 3, .hash = "70f1c8d", .action = .reset, .message = "moving to HEAD~1", .age_ms = 86_400_000 },
        },
    });
}
```

## Reference

From [`src/widget/reflog_view.zig`](../../src/widget/reflog_view.zig).

```zig
pub const ReflogView = struct {
    entries: []const ReflogEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "Reflog is empty",
    focused: bool = true,
    style: Style = .{},
    hash_style: Style = Style.default.withFg(.yellow),
    commit_style: Style = Style.default.withFg(.green),
    checkout_style: Style = Style.default.withFg(.cyan),
    rebase_style: Style = Style.default.withFg(.magenta),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, restore: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ReflogView) ?Request;

    /// Enter inspects a reflog entry, and `r` asks to restore `HEAD` to it.
    pub fn handleKey(self: *ReflogView, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *ReflogView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReflogView, area: Rect, buf: *Buffer) void;
};

pub const ReflogEntry = struct {
    index: u32 = 0,
    hash: []const u8,
    action: enum { commit, checkout, rebase, reset, merge } = .commit,
    message: []const u8,
    age_ms: u64 = 0,
};
```
