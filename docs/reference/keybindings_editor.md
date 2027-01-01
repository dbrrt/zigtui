# KeybindingsEditor

`KeybindingsEditor`: VS Code-style Keyboard Shortcuts editor
(`Ctrl+K Ctrl+S`) listing commands, key chords, `when` clauses, source
tags, conflict badges, and live filtering.

![KeybindingsEditor](../screenshots/keybindings_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKeybindingsEditor(s: *Stage) !void {
    try s.widget(zui.code.KeybindingsEditor{
        .items = &.{
            .{ .command = "workbench.action.quickOpen", .chord = "Ctrl+P", .source = .default },
            .{ .command = "editor.action.formatDocument", .chord = "Shift+Alt+F", .when = "editorTextFocus", .source = .user, .conflict = true },
            .{ .command = "workbench.action.terminal.toggle", .chord = "Ctrl+`", .source = .default },
            .{ .command = "editor.action.rename", .chord = "F2", .when = "editorHasRename", .source = .extension },
        },
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/keybindings_editor.zig`](../../src/widget/keybindings_editor.zig).

```zig
/// Searchable VS Code-style Keyboard Shortcuts table.
pub const KeybindingsEditor = struct {
    items: []const KeybindingItem = &.{},
    conflicts_only: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    query: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No matching keybindings",
    focused: bool = true,
    pending: ?KeybindingRequest = null,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    key_style: Style = Style.default.withFg(.cyan).withBold(),
    badge_style: Style = Style.default.withFg(.yellow),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last keybinding action request, once.
    pub fn takeRequest(self: *KeybindingsEditor) ?KeybindingRequest;

    /// Number of bindings flagged as conflicting.
    pub fn conflictCount(self: KeybindingsEditor) usize;

    /// Number of rows visible under the active filter.
    pub fn visibleCount(self: KeybindingsEditor) usize;

    /// Original index in `items` for visible row `vis_row`.
    pub fn itemIndexAt(self: KeybindingsEditor, vis_row: usize) ?usize;

    pub fn handleKey(self: *KeybindingsEditor, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *KeybindingsEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KeybindingsEditor, area: Rect, buf: *Buffer) void;
};

/// Origin of a keybinding rule.
pub const KeybindingSource = enum {
    default,
    user,
    extension,
};

/// One command-to-keybinding mapping row.
pub const KeybindingItem = struct {
    /// Command identifier, e.g. `"workbench.action.quickOpen"`.
    command: []const u8,
    /// Bound key chord, e.g. `"Ctrl+P"` or `"Ctrl+K Ctrl+S"`. Empty if unbound.
    chord: []const u8 = "",
    /// Context expression, e.g. `"editorTextFocus"`.
    when: []const u8 = "",
    source: KeybindingSource = .default,
    /// True if another binding shares the same chord and context.
    conflict: bool = false,
};

/// User intent emitted by `KeybindingsEditor`.
pub const KeybindingAction = enum {
    rebind,
    remove,
    reset,
    edit_when,
};

/// Action paired with the target index in `items`.
pub const KeybindingRequest = struct {
    action: KeybindingAction,
    index: usize,
};
```
