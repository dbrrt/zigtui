# WorkspaceBuffers

`WorkspaceBuffers`: open editor buffer list with pin and unsaved markers,
language tags, and keyboard actions to open, pin, or close buffers.

![WorkspaceBuffers](../screenshots/workspace_buffers.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWorkspaceBuffers(s: *Stage) !void {
    try s.widget(zui.code.WorkspaceBuffers{
        .selected = 1,
        .buffers = &.{
            .{ .path = "src/menu.zig", .language = "zig", .lines = 312, .pinned = true },
            .{ .path = "src/order.zig", .language = "zig", .lines = 486, .dirty = true, .pinned = true },
            .{ .path = "recipes/shoyu.toml", .language = "toml", .lines = 74, .dirty = true },
            .{ .path = "sql/closing.sql", .language = "sql", .lines = 128 },
        },
    });
}
```

## Reference

From [`src/widget/workspace_buffers.zig`](../../src/widget/workspace_buffers.zig).

```zig
pub const WorkspaceBuffers = struct {
    buffers: []const BufferEntry = &.{},
    show_language: bool = true,
    show_lines: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No open buffers",
    focused: bool = true,
    style: Style = .{},
    pinned_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: BufferAction, index: usize };

    /// Pending `open`, `close`, or `toggle_pin` action, once.
    pub fn takeRequest(self: *WorkspaceBuffers) ?Request;

    /// Enter opens; `x`/Delete closes; `p` toggles pin on the selected buffer.
    pub fn handleKey(self: *WorkspaceBuffers, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *WorkspaceBuffers, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WorkspaceBuffers, area: Rect, buf: *Buffer) void;
};

pub const BufferAction = enum { open, close, toggle_pin };

pub const BufferEntry = struct {
    path: []const u8,
    language: []const u8 = "",
    lines: u32 = 0,
    dirty: bool = false,
    pinned: bool = false,
};
```
