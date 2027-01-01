# LaunchConfigPicker

`LaunchConfigPicker`: VS Code-style Run & Debug configuration selector
(`launch.json`) with single and compound profiles, launch/attach badges,
F5/Enter run trigger, edit `launch.json`, and add-config actions.

![LaunchConfigPicker](../screenshots/launch_config_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLaunchConfigPicker(s: *Stage) !void {
    try s.widget(zui.dev.LaunchConfigPicker{
        .configs = &.{
            .{ .name = "Debug app", .kind = .launch, .adapter = "lldb", .target = "zig-out/bin/app" },
            .{ .name = "Run unit tests", .kind = .test_suite, .adapter = "zig test", .running = true },
            .{ .name = "Attach to server", .kind = .attach, .adapter = "gdb", .target = "pid:4182" },
            .{ .name = "Server + Client", .kind = .compound, .target = "2 configs" },
        },
        .selected = 0,
    });
}
```

## Reference

From [`src/widget/launch_config_picker.zig`](../../src/widget/launch_config_picker.zig).

```zig
/// VS Code-style Run & Debug configuration picker.
pub const LaunchConfigPicker = struct {
    configs: []const LaunchConfig = &.{},
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No launch configurations",
    focused: bool = true,
    pending: ?LaunchRequest = null,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    on_style: Style = Style.default.withFg(.green).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last launch request, once.
    pub fn takeRequest(self: *LaunchConfigPicker) ?LaunchRequest;

    /// Number of configurations currently marked running.
    pub fn runningCount(self: LaunchConfigPicker) usize;

    pub fn handleKey(self: *LaunchConfigPicker, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *LaunchConfigPicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LaunchConfigPicker, area: Rect, buf: *Buffer) void;
};

/// Debug launch request type.
pub const LaunchKind = enum {
    launch,
    attach,
    compound,
    test_suite,
};

/// One debug / run configuration from `launch.json`.
pub const LaunchConfig = struct {
    /// Display name, e.g. `"Debug zig-out/bin/app"`.
    name: []const u8,
    kind: LaunchKind = .launch,
    /// Debugger or runtime adapter, e.g. `"lldb"`, `"gdb"`, `"zig test"`.
    adapter: []const u8 = "",
    /// Target executable, PID, or compound member summary.
    target: []const u8 = "",
    /// True if this configuration is currently running.
    running: bool = false,
};

/// User intent emitted by `LaunchConfigPicker`.
pub const LaunchAction = enum {
    start_debug,
    start_no_debug,
    stop,
    edit_json,
    add_config,
};

/// Action paired with the target index in `configs` (0 for `edit_json`/`add_config`).
pub const LaunchRequest = struct {
    action: LaunchAction,
    index: usize,
};
```
