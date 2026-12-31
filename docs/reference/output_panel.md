# OutputPanel

`OutputPanel`: VS Code-style bottom workbench panel with Problems, Output,
Debug Console, and Terminal tabs, channel badge, severity-styled output
lines, and maximize/clear/close controls. Call `contentArea` to host custom
widgets (such as `DiagnosticsList` or `TerminalPane`) inside other tabs.

![OutputPanel](../screenshots/output_panel.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOutputPanel(s: *Stage) !void {
    try s.widget(zui.code.OutputPanel{
        .tabs = &.{
            .{ .title = "PROBLEMS", .badge = 2 },
            .{ .title = "OUTPUT" },
            .{ .title = "DEBUG CONSOLE" },
            .{ .title = "TERMINAL" },
        },
        .active_tab = 1,
        .channel = "zls",
        .lines = &.{
            .{ .timestamp = "10:14:01", .source = "zls", .message = "workspace indexed (484 files)", .severity = .info },
            .{ .timestamp = "10:14:03", .source = "build", .message = "unused local variable 'tmp'", .severity = .warning },
            .{ .timestamp = "10:14:05", .source = "build", .message = "expected type 'u16', found 'usize'", .severity = .err },
        },
    });
}
```

## Reference

From [`src/widget/output_panel.zig`](../../src/widget/output_panel.zig).

```zig
pub const OutputPanel = struct {
    tabs: []const OutputPanelTab = &.{},
    active_tab: usize = 0,
    /// Optional channel label shown on the right of the header (e.g. "Build", "zls").
    channel: []const u8 = "",
    lines: []const OutputLine = &.{},
    selected: usize = 0,
    offset: usize = 0,
    follow_tail: bool = true,
    maximized: bool = false,
    show_timestamps: bool = true,
    show_sources: bool = true,
    action: ?OutputPanelAction = null,
    empty_text: []const u8 = "No output",
    focused: bool = true,
    style: Style = .{},
    tab_active_style: Style = Style.default.withFg(.cyan).withBold().withUnderline(),
    tab_inactive_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.yellow).withBold(),
    border_style: Style = Style.default.withDim(),
    channel_style: Style = Style.default.withFg(.magenta),
    trace_style: Style = Style.default.withDim(),
    info_style: Style = .{},
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red).withBold(),
    selected_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the pending panel action, once.
    pub fn takeAction(self: *OutputPanel) ?OutputPanelAction;

    /// Inner body area below the panel tab bar and divider, for hosting
    /// external tab content (such as `DiagnosticsList` or `TerminalPane`).
    pub fn contentArea(self: OutputPanel, area: Rect) Rect;

    /// Count of lines with `.err` severity.
    pub fn errorCount(self: OutputPanel) usize;

    pub fn handleKey(self: *OutputPanel, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *OutputPanel, event: MouseEvent, area: Rect) bool;

    pub fn render(self: OutputPanel, area: Rect, buf: *Buffer) void;
};

pub const OutputPanelTab = struct {
    title: []const u8,
    badge: u32 = 0,
};

pub const OutputSeverity = enum {
    trace,
    info,
    warning,
    err,
};

pub const OutputLine = struct {
    timestamp: []const u8 = "",
    source: []const u8 = "",
    message: []const u8,
    severity: OutputSeverity = .info,
};

pub const OutputPanelAction = enum {
    switch_tab,
    clear,
    toggle_maximize,
    close,
};
```
