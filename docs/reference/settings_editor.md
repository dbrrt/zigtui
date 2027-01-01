# SettingsEditor

`SettingsEditor`: VS Code-style searchable Settings editor (`Ctrl+,`) with
User/Workspace scope tabs, modified-only filter, type-aware controls, and
reset-to-default requests.

![SettingsEditor](../screenshots/settings_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSettingsEditor(s: *Stage) !void {
    try s.widget(zui.code.SettingsEditor{
        .items = &.{
            .{ .id = "editor.tabSize", .category = "Editor", .title = "Tab Size", .kind = .number, .value = "4", .default_value = "4" },
            .{ .id = "editor.wordWrap", .category = "Editor", .title = "Word Wrap", .kind = .choice, .value = "on", .default_value = "off", .modified = true },
            .{ .id = "files.autoSave", .category = "Files", .title = "Auto Save", .kind = .boolean, .value = "true", .default_value = "false", .modified = true },
            .{ .id = "editor.fontFamily", .category = "Editor", .title = "Font", .kind = .text, .value = "JetBrains Mono" },
        },
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/settings_editor.zig`](../../src/widget/settings_editor.zig).

```zig
/// Searchable VS Code-style Settings editor with User/Workspace scopes.
pub const SettingsEditor = struct {
    items: []const SettingItem = &.{},
    scope: SettingsScope = .user,
    /// Show only settings whose `modified` flag is true.
    modified_only: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    query: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No matching settings",
    focused: bool = true,
    pending: ?SettingsRequest = null,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    selected_style: Style = Style.default.withReverse(),
    key_style: Style = Style.default.withFg(.cyan),
    value_style: Style = Style.default.withFg(.green),
    on_style: Style = Style.default.withFg(.green).withBold(),
    off_style: Style = Style.default.withDim(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last setting action request, once.
    pub fn takeRequest(self: *SettingsEditor) ?SettingsRequest;

    /// Number of settings currently marked modified.
    pub fn modifiedCount(self: SettingsEditor) usize;

    /// Number of settings visible under the active filter.
    pub fn visibleCount(self: SettingsEditor) usize;

    /// Original index in `items` for visible row `vis_row`.
    pub fn itemIndexAt(self: SettingsEditor, vis_row: usize) ?usize;

    /// Currently selected setting index in `items`.
    pub fn selectedIndex(self: SettingsEditor) ?usize;

    pub fn handleKey(self: *SettingsEditor, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SettingsEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SettingsEditor, area: Rect, buf: *Buffer) void;
};

/// Where a setting value applies.
pub const SettingsScope = enum {
    user,
    workspace,
};

/// Input control kind for a setting entry.
pub const SettingKind = enum {
    boolean,
    choice,
    text,
    number,
};

/// One configurable editor or workbench setting.
pub const SettingItem = struct {
    /// Dot-separated identifier, e.g. `"editor.tabSize"`.
    id: []const u8,
    /// Section or category, e.g. `"Editor"`.
    category: []const u8 = "",
    /// Human-readable title.
    title: []const u8,
    /// Short explanation displayed beside or below the setting.
    description: []const u8 = "",
    kind: SettingKind = .text,
    /// Current serialized value (e.g. `"true"`, `"4"`, `"on"`).
    value: []const u8 = "",
    /// Default serialized value for comparison and reset hints.
    default_value: []const u8 = "",
    /// True when the current value differs from default.
    modified: bool = false,
};

/// User intent emitted by `SettingsEditor`.
pub const SettingsAction = enum {
    toggle,
    edit,
    cycle_next,
    cycle_prev,
    reset,
    switch_scope,
};

/// Action paired with the target setting index (0 for `switch_scope`).
pub const SettingsRequest = struct {
    action: SettingsAction,
    index: usize,
};
```
