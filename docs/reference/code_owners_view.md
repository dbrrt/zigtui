# CodeOwnersView

`CodeOwnersView`: path ownership rule table showing matched owner teams,
changed-file counts, and required approval progress.

![CodeOwnersView](../screenshots/code_owners_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCodeOwnersView(s: *Stage) !void {
    try s.widget(zui.git.CodeOwnersView{
        .selected = 1,
        .rules = &.{
            .{ .pattern = "src/pos/**", .owners = "@floor-eng @ken", .approvals = 2, .required = 2, .files_matched = 5 },
            .{ .pattern = "src/billing/**", .owners = "@ledger-team", .approvals = 1, .required = 2, .files_matched = 3 },
            .{ .pattern = "recipes/*.toml", .owners = "@head-chef", .approvals = 1, .required = 1, .files_matched = 4 },
            .{ .pattern = "deploy/**", .owners = "@sre-oncall", .approvals = 0, .required = 1, .files_matched = 2 },
        },
    });
}
```

## Reference

From [`src/widget/code_owners_view.zig`](../../src/widget/code_owners_view.zig).

```zig
pub const CodeOwnersView = struct {
    rules: []const OwnerRule = &.{},
    show_header: bool = true,
    show_files: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No CODEOWNERS rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    owner_accent_style: Style = Style.default.withFg(.cyan),
    satisfied_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Rule index selected with Enter or double-click, once.
    pub fn takePicked(self: *CodeOwnersView) ?usize;

    pub fn handleKey(self: *CodeOwnersView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *CodeOwnersView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CodeOwnersView, area: Rect, buf: *Buffer) void;
};

pub const OwnerRule = struct {
    pattern: []const u8,
    owners: []const u8,
    approvals: u16 = 0,
    required: u16 = 1,
    files_matched: u16 = 0,
};
```
