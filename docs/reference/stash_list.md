# StashList

`StashList`: saved changes set aside from a working tree, with the branch
they came from and how many files they touch.

![StashList](../screenshots/stash_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStashList(s: *Stage) !void {
    try s.widget(zui.git.StashList{
        .selected = 1,
        .stashes = &.{
            .{ .name = "stash@{0}", .branch = "winter-menu", .message = "try roasted garlic oil", .files = 4, .age_ms = 1_500_000 },
            .{ .name = "stash@{1}", .branch = "main", .message = "split bar and table tabs", .files = 7, .age_ms = 14_400_000 },
            .{ .name = "stash@{2}", .branch = "receipts", .message = "round tax to nearest yen", .files = 2, .age_ms = 172_800_000 },
            .{ .name = "stash@{3}", .branch = "main", .message = "old lunch specials", .files = 1, .age_ms = 604_800_000 },
        },
    });
}
```

## Reference

From [`src/widget/stash_list.zig`](../../src/widget/stash_list.zig).

```zig
pub const StashList = struct {
    stashes: []const StashEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No stashes",
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, apply: usize, pop: usize, drop: usize };

    /// What the user asked to do with a stash, once.
    pub fn takeRequest(self: *StashList) ?Request;

    /// Space inspects, Enter applies, `p` pops, and `x` or Delete drops.
    pub fn handleKey(self: *StashList, key: Key, area: Rect) bool;

    /// A click selects, a double click applies, and the wheel scrolls.
    pub fn handleMouse(self: *StashList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StashList, area: Rect, buf: *Buffer) void;
};

pub const StashEntry = struct {
    /// Such as `stash@{0}`.
    name: []const u8,
    branch: []const u8 = "",
    message: []const u8 = "",
    files: u32 = 0,
    age_ms: u64 = 0,
};
```
