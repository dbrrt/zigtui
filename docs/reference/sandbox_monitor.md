# SandboxMonitor

`SandboxMonitor`: agent sandbox runtime header with network/filesystem
policy pills, command history, touched paths, and a stop request.

![SandboxMonitor](../screenshots/sandbox_monitor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSandboxMonitor(s: *Stage) !void {
    try s.widget(zui.ai.SandboxMonitor{
        .name = "recipe-cost-sbx",
        .state = .running,
        .network_policy = "isolated",
        .fs_policy = "rw:/menus",
        .selected = 0,
        .commands = &.{
            .{ .cmd = "zig test src/costing.zig", .touched_path = "menus/autumn.toml", .exit_code = 0, .duration_ms = 420 },
            .{ .cmd = "sqlite3 pantry.db .dump", .touched_path = "menus/stock.sql", .exit_code = 0, .duration_ms = 85 },
            .{ .cmd = "curl https://fx.example/jpy", .touched_path = "net:443", .exit_code = 7, .duration_ms = 12 },
        },
    });
}
```

## Reference

From [`src/widget/sandbox_monitor.zig`](../../src/widget/sandbox_monitor.zig).

```zig
pub const SandboxMonitor = struct {
    name: []const u8 = "sandbox",
    state: SandboxState = .running,
    network_policy: []const u8 = "isolated",
    fs_policy: []const u8 = "rw:/work",
    commands: []const SandboxCommand = &.{},
    selected: usize = 0,
    offset: usize = 0,
    stop_requested: bool = false,
    empty_text: []const u8 = "No commands executed",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    policy_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns whether a sandbox stop was requested (`s` or `x`), once.
    pub fn takeStopRequest(self: *SandboxMonitor) bool;

    pub fn handleKey(self: *SandboxMonitor, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SandboxMonitor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SandboxMonitor, area: Rect, buf: *Buffer) void;
};

pub const SandboxState = enum { running, idle, stopped, blocked };

pub const SandboxCommand = struct {
    cmd: []const u8,
    touched_path: []const u8 = "",
    exit_code: i16 = 0,
    duration_ms: u32 = 0,
};
```
