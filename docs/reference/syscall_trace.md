# SyscallTrace

`SyscallTrace`: system-call trace log with formatted arguments, error return
highlighting, proportional duration bars, and an errors-only filter (`e`).

![SyscallTrace](../screenshots/syscall_trace.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSyscallTrace(s: *Stage) !void {
    try s.widget(zui.dev.SyscallTrace{
        .selected = 2,
        .entries = &.{
            .{ .name = "openat", .args = "\"menus/autumn.toml\"", .result = "4", .duration_us = 95 },
            .{ .name = "read", .args = "fd=4, 4096", .result = "1842", .duration_us = 60 },
            .{ .name = "connect", .args = "printer:9100", .result = "-ECONNREFUSED", .is_error = true, .duration_us = 640 },
            .{ .name = "write", .args = "fd=2, \"retry kds\"", .result = "9", .duration_us = 35 },
        },
    });
}
```

## Reference

From [`src/widget/syscall_trace.zig`](../../src/widget/syscall_trace.zig).

```zig
pub const SyscallTrace = struct {
    entries: []const SyscallEntry = &.{},
    errors_only: bool = false,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No syscalls",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    name_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    slow_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Source entry index picked with Enter or double-click, once.
    pub fn takePicked(self: *SyscallTrace) ?usize;

    pub fn handleKey(self: *SyscallTrace, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SyscallTrace, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SyscallTrace, area: Rect, buf: *Buffer) void;
};

pub const SyscallEntry = struct {
    name: []const u8,
    args: []const u8 = "",
    result: []const u8 = "0",
    is_error: bool = false,
    duration_us: u32 = 0,
};
```
