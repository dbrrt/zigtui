# DebugConsole

`DebugConsole`: VS Code-style interactive Debug Console combining an
expression prompt (`>`) with severity-styled evaluation results, stdout,
stderr, and expandable object inspection entries.

![DebugConsole](../screenshots/debug_console.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDebugConsole(s: *Stage) !void {
    try s.widget(zui.dev.DebugConsole{
        .entries = &.{
            .{ .kind = .input, .text = "frame.locals.count" },
            .{ .kind = .result, .text = "4", .source = "eval" },
            .{ .kind = .stdout, .text = "Listening on 127.0.0.1:8080", .source = "server.zig:21" },
            .{ .kind = .warning, .text = "Slow query: 142ms", .source = "db.zig:88" },
        },
    });
}
```

## Reference

From [`src/widget/debug_console.zig`](../../src/widget/debug_console.zig).

```zig
/// Interactive VS Code-style Debug Console with expression evaluator prompt.
pub const DebugConsole = struct {
    entries: []const DebugConsoleEntry = &.{},
    input: Filter = .{},
    selected: usize = 0,
    offset: usize = 0,
    follow_tail: bool = true,
    /// True when typing goes to the `>` expression prompt; false navigates history.
    prompt_focused: bool = true,
    placeholder: []const u8 = "Evaluate expression...",
    empty_text: []const u8 = "Debug console is empty",
    focused: bool = true,
    pending: ?DebugConsoleAction = null,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red).withBold(),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last console action (`evaluate` or `clear`), once.
    /// On `evaluate`, read `self.input.text()` before clearing `self.input`.
    pub fn takeAction(self: *DebugConsole) ?DebugConsoleAction;

    /// Number of error entries in `entries`.
    pub fn errorCount(self: DebugConsole) usize;

    pub fn handleKey(self: *DebugConsole, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *DebugConsole, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DebugConsole, area: Rect, buf: *Buffer) void;
};

/// Entry category inside `DebugConsole`.
pub const DebugConsoleKind = enum {
    input,
    result,
    stdout,
    warning,
    err,
};

/// One line in the debug console transcript.
pub const DebugConsoleEntry = struct {
    kind: DebugConsoleKind = .result,
    text: []const u8,
    /// Optional source location, e.g. `"main.zig:42"`.
    source: []const u8 = "",
    /// Nesting level for expanded structured values.
    depth: u8 = 0,
};

/// User intent emitted by `DebugConsole`.
pub const DebugConsoleAction = enum {
    evaluate,
    clear,
};
```
