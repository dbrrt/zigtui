# ApiDiffView

`ApiDiffView`: public symbol surface comparison flagging breaking signature
edits, removed exports, compatible updates, and new additions.

![ApiDiffView](../screenshots/api_diff_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawApiDiffView(s: *Stage) !void {
    try s.widget(zui.code.ApiDiffView{
        .title = "Public API Diff",
        .version_range = "v0.4..v0.5",
        .selected = 0,
        .changes = &.{
            .{ .symbol = "whiskEmulsion", .kind = .breaking_edit, .old_sig = "(f32) Sauce", .new_sig = "(f32, u16) !Sauce" },
            .{ .symbol = "legacyRoux", .kind = .removed_export, .old_sig = "fn () Roux" },
            .{ .symbol = "clarifyButter", .kind = .added_export, .new_sig = "fn (u16) !Butter" },
            .{ .symbol = "simmerStock", .kind = .compatible_edit, .old_sig = "(u16) void", .new_sig = "(u32) void" },
        },
    });
}
```

## Reference

From [`src/widget/api_diff_view.zig`](../../src/widget/api_diff_view.zig).

```zig
pub const ApiDiffView = struct {
    title: []const u8 = "Public API Diff",
    version_range: []const u8 = "",
    changes: []const ApiSymbolDiff = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_old_sig: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No public API surface changes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    breaking_danger_style: Style = Style.default.withFg(.red).withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    compat_info_style: Style = Style.default.withFg(.cyan),
    version_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn breakingCount(self: ApiDiffView) usize;

    pub fn takeInspect(self: *ApiDiffView) ?usize;

    pub fn kindBadge(k: ApiChangeKind) []const u8;

    pub fn handleKey(self: *ApiDiffView, key: Key) bool;

    pub fn handleMouse(self: *ApiDiffView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ApiDiffView, area: Rect, buf: *Buffer) void;
};

pub const ApiChangeKind = enum {
    breaking_edit,
    removed_export,
    added_export,
    compatible_edit,
};

pub const ApiSymbolDiff = struct {
    symbol: []const u8,
    kind: ApiChangeKind = .added_export,
    old_sig: []const u8 = "",
    new_sig: []const u8 = "",
};
```
