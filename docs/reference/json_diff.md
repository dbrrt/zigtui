# JsonDiff

`JsonDiff`: structural comparison of two JSON values by path, showing added,
removed, and changed keys with change-kind filtering (`f`).

![JsonDiff](../screenshots/json_diff.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawJsonDiff(s: *Stage) !void {
    try s.widget(zui.JsonDiff{
        .title = "autumn_menu.json",
        .selected = 0,
        .entries = &.{
            .{ .path = "$.ramen.shoyu.price", .kind = .changed, .before = "1500", .after = "1650" },
            .{ .path = "$.ramen.miso.ajitama", .kind = .added, .after = "true" },
            .{ .path = "$.drinks.plum_soda", .kind = .removed, .before = "\"seasonal\"" },
            .{ .path = "$.tax_pct", .kind = .unchanged, .after = "10" },
        },
    });
}
```

## Reference

From [`src/widget/json_diff.zig`](../../src/widget/json_diff.zig).

```zig
pub const JsonDiff = struct {
    title: []const u8 = "json diff",
    entries: []const JsonDiffEntry = &.{},
    filter: JsonDiffFilter = .all,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No JSON differences",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    path_accent_style: Style = Style.default.withFg(.cyan),
    added_success_style: Style = Style.default.withFg(.green),
    removed_danger_style: Style = Style.default.withFg(.red),
    changed_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Source entry index picked with Enter or double-click, once.
    pub fn takePicked(self: *JsonDiff) ?usize;

    pub fn handleKey(self: *JsonDiff, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *JsonDiff, event: MouseEvent, area: Rect) bool;

    pub fn render(self: JsonDiff, area: Rect, buf: *Buffer) void;
};

pub const JsonDiffKind = enum { added, removed, changed, unchanged };

pub const JsonDiffFilter = enum { all, changes_only, added, removed, changed };

pub const JsonDiffEntry = struct {
    path: []const u8,
    kind: JsonDiffKind = .changed,
    before: []const u8 = "",
    after: []const u8 = "",
};
```
