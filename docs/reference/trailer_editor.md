# TrailerEditor

`TrailerEditor`: structured commit-footer editor (`Co-authored-by`,
`Fixes`, `Signed-off-by`, `Reviewed-by`) with contact completion hint.

![TrailerEditor](../screenshots/trailer_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTrailerEditor(s: *Stage) !void {
    try s.widget(zui.git.TrailerEditor{
        .title = "Commit Trailers",
        .suggestion = "Marie <marie@bistro.dev>",
        .trailers = &.{
            .{ .key = "Signed-off-by", .value = "Auguste <auguste@bistro.dev>", .verified = true },
            .{ .key = "Co-authored-by", .value = "Marie <marie@", .verified = false },
            .{ .key = "Reviewed-by", .value = "Ferran <ferran@lab.es>", .verified = true },
            .{ .key = "Fixes", .value = "#412", .verified = true },
        },
    });
}
```

## Reference

From [`src/widget/trailer_editor.zig`](../../src/widget/trailer_editor.zig).

```zig
pub const TrailerEditor = struct {
    title: []const u8 = "Commit Trailers",
    trailers: []const CommitTrailerRow = &.{},
    suggestion: []const u8 = "",
    selected: usize = 0,
    insert_requested: ?usize = null,
    show_suggestion: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No commit trailers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    key_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    val_info_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    hint_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInsert(self: *TrailerEditor) ?usize;

    pub fn handleKey(self: *TrailerEditor, key: Key) bool;

    pub fn handleMouse(self: *TrailerEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TrailerEditor, area: Rect, buf: *Buffer) void;
};

pub const CommitTrailerRow = struct {
    key: []const u8,
    value: []const u8,
    verified: bool = true,
};
```
