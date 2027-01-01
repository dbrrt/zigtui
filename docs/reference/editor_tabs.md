# EditorTabs

`EditorTabs`: horizontal open-editor tab strip with dirty dots, pinned
markers, italic preview tabs, diagnostic tints, close buttons, overflow
indicators, and split-editor trigger.

![EditorTabs](../screenshots/editor_tabs.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEditorTabs(s: *Stage) !void {
    try s.widget(zui.code.EditorTabs{
        .active = 1,
        .tabs = &.{
            .{ .title = "main.zig", .pinned = true },
            .{ .title = "code_editor.zig", .dirty = true },
            .{ .title = "parser.zig", .errors = 2 },
            .{ .title = "README.md", .preview = true },
        },
    });
}
```

## Reference

From [`src/widget/editor_tabs.zig`](../../src/widget/editor_tabs.zig).

```zig
pub const EditorTabs = struct {
    tabs: []const EditorTab = &.{},
    active: usize = 0,
    offset: usize = 0,
    show_close: bool = true,
    show_split_button: bool = true,
    request: ?EditorTabRequest = null,
    empty_text: []const u8 = "No open editors",
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withBold().withReverse(),
    inactive_style: Style = Style.default.withDim(),
    dirty_style: Style = Style.default.withFg(.yellow).withBold(),
    pinned_style: Style = Style.default.withFg(.cyan).withBold(),
    error_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    close_style: Style = Style.default.withDim(),
    divider_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    /// What `follow` last scrolled to.
    followed: ?Followed = null,

    /// Returns the pending tab action request, once.
    pub fn takeRequest(self: *EditorTabs) ?EditorTabRequest;

    /// Number of unsaved (dirty) tabs.
    pub fn dirtyCount(self: EditorTabs) usize;

    /// Scrolls to the active tab after it, the number of tabs or the width
    /// changed. In between, the arrows at the ends scroll freely. Call it
    /// before `render`, with the same area.
    pub fn follow(self: *EditorTabs, area: Rect) void;

    /// Tab index whose close button is at `pos`, or null.
    pub fn closeTabAt(self: EditorTabs, pos: geometry.Position, area: Rect) ?usize;

    pub fn handleKey(self: *EditorTabs, key: Key) bool;

    pub fn handleMouse(self: *EditorTabs, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EditorTabs, area: Rect, buf: *Buffer) void;
};

pub const EditorTabAction = enum {
    select,
    close,
    toggle_pin,
    split_right,
    move_left,
    move_right,
};

pub const EditorTabRequest = struct {
    action: EditorTabAction,
    index: usize,
};

pub const EditorTab = struct {
    title: []const u8,
    language: []const u8 = "",
    dirty: bool = false,
    pinned: bool = false,
    /// Preview tabs render in italics until edited or pinned.
    preview: bool = false,
    errors: u16 = 0,
    warnings: u16 = 0,
};
```
