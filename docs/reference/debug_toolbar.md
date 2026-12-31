# DebugToolbar

`DebugToolbar`: VS Code-style debugger execution bar with Continue/Pause,
Step Over, Step Into, Step Out, Restart, and Stop controls, session status
badge, and current pause location.

![DebugToolbar](../screenshots/debug_toolbar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDebugToolbar(s: *Stage) !void {
    try s.widget(zui.dev.DebugToolbar{
        .session = "lldb",
        .state = .paused,
        .location = "code_editor.zig:142",
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/debug_toolbar.zig`](../../src/widget/debug_toolbar.zig).

```zig
pub const DebugToolbar = struct {
    session: []const u8 = "Debug",
    state: DebugState = .paused,
    /// Optional stop location shown on the right (e.g. "main.zig:42").
    location: []const u8 = "",
    selected: usize = 0,
    command: ?DebugCommand = null,
    show_labels: bool = false,
    focused: bool = true,
    style: Style = .{},
    running_style: Style = Style.default.withFg(.green).withBold(),
    paused_style: Style = Style.default.withFg(.yellow).withBold(),
    stopped_style: Style = Style.default.withDim(),
    control_style: Style = Style.default.withFg(.cyan).withBold(),
    stop_style: Style = Style.default.withFg(.red).withBold(),
    disabled_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the pending debugger command, once.
    pub fn takeCommand(self: *DebugToolbar) ?DebugCommand;

    /// Whether `cmd` is currently enabled given `state`.
    pub fn isEnabled(self: DebugToolbar, cmd: DebugCommand) bool;

    pub fn handleKey(self: *DebugToolbar, key: Key) bool;

    pub fn handleMouse(self: *DebugToolbar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DebugToolbar, area: Rect, buf: *Buffer) void;
};

pub const DebugState = enum {
    stopped,
    running,
    paused,
};

pub const DebugCommand = enum {
    continue_or_pause,
    step_over,
    step_into,
    step_out,
    restart,
    stop,
};
```
