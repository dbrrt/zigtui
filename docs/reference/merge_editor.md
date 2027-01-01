# MergeEditor

`MergeEditor`: VS Code-style interactive 3-way merge conflict editor showing
Current (`HEAD`) vs Incoming (`branch`) hunks side-by-side or stacked, with
conflict navigation and Accept Current / Incoming / Both / Reset actions.

![MergeEditor](../screenshots/merge_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMergeEditor(s: *Stage) !void {
    try s.widget(zui.code.MergeEditor{
        .file_path = "src/editor.zig",
        .current_label = "Current (HEAD)",
        .incoming_label = "Incoming (feat/tabs)",
        .conflicts = &.{
            .{
                .line = 42,
                .current = &.{ "const max_tabs = 16;", "return max_tabs;" },
                .incoming = &.{ "const max_tabs = 32;", "return max_tabs;" },
                .choice = .unresolved,
            },
            .{
                .line = 91,
                .current = &.{"try flush();"},
                .incoming = &.{"try flushAll();"},
                .choice = .incoming,
            },
        },
    });
}
```

## Reference

From [`src/widget/merge_editor.zig`](../../src/widget/merge_editor.zig).

```zig
/// Interactive VS Code-style 3-way merge conflict resolver.
pub const MergeEditor = struct {
    file_path: []const u8 = "",
    current_label: []const u8 = "Current (HEAD)",
    incoming_label: []const u8 = "Incoming",
    conflicts: []const MergeConflict = &.{},
    selected: usize = 0,
    scroll: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No merge conflicts",
    focused: bool = true,
    pending: ?MergeRequest = null,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_style: Style = Style.default.withFg(.green),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    success_style: Style = Style.default.withFg(.green).withBold(),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last merge resolution request, once.
    pub fn takeRequest(self: *MergeEditor) ?MergeRequest;

    /// Number of conflicts that have a chosen resolution.
    pub fn resolvedCount(self: MergeEditor) usize;

    pub fn handleKey(self: *MergeEditor, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *MergeEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MergeEditor, area: Rect, buf: *Buffer) void;
};

/// Resolution state of one merge conflict hunk.
pub const MergeChoice = enum {
    unresolved,
    current,
    incoming,
    both,
};

/// One conflict hunk between `current` (ours) and `incoming` (theirs).
pub const MergeConflict = struct {
    /// 1-based starting line in the file.
    line: u32 = 1,
    /// Optional symbol or section hint.
    context: []const u8 = "",
    /// Lines from the current (`HEAD`) side.
    current: []const []const u8 = &.{},
    /// Lines from the incoming branch side.
    incoming: []const []const u8 = &.{},
    choice: MergeChoice = .unresolved,
};

/// User intent emitted by `MergeEditor`.
pub const MergeAction = enum {
    accept_current,
    accept_incoming,
    accept_both,
    reset,
    complete_merge,
};

/// Action paired with the target conflict index (0 for `complete_merge`).
pub const MergeRequest = struct {
    action: MergeAction,
    index: usize,
};
```
