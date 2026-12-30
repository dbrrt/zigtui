# TagList

`TagList`: release tags with their commit, signature check, age, and keys
to create, push, or delete them.

![TagList](../screenshots/tag_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTagList(s: *Stage) !void {
    try s.widget(zui.git.TagList{
        .selected = 0,
        .tags = &.{
            .{ .name = "v2.6.0", .commit = "8a41c2f", .message = "winter tasting menu", .signature = .verified, .pushed = false, .age_ms = 1_800_000 },
            .{ .name = "v2.5.2", .commit = "3b19e04", .message = "round tax to nearest yen", .signature = .verified, .age_ms = 86_400_000 * 4 },
            .{ .name = "v2.5.1", .commit = "d10c77a", .message = "retry receipt printer", .age_ms = 86_400_000 * 11 },
            .{ .name = "v2.5.0", .commit = "77f201b", .message = "bar tab split", .signature = .verified, .age_ms = 86_400_000 * 24 },
        },
    });
}
```

## Reference

From [`src/widget/tag_list.zig`](../../src/widget/tag_list.zig).

```zig
pub const TagList = struct {
    tags: []const GitTag = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No tags",
    focused: bool = true,
    style: Style = .{},
    tag_style: Style = Style.default.withFg(.yellow).withBold(),
    verified_style: Style = Style.default.withFg(.green),
    danger_style: Style = Style.default.withFg(.red),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { checkout: usize, create, push: usize, delete: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *TagList) ?Request;

    /// `n` creates a tag, Enter checks one out, `p` pushes it, and `x` or
    /// Delete removes it.
    pub fn handleKey(self: *TagList, key: Key, area: Rect) bool;

    /// A click selects, a double click checks out the tag, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *TagList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TagList, area: Rect, buf: *Buffer) void;
};

pub const GitTag = struct {
    name: []const u8,
    commit: []const u8 = "",
    message: []const u8 = "",
    signature: enum { unsigned, verified, bad } = .unsigned,
    pushed: bool = true,
    age_ms: u64 = 0,
};
```
