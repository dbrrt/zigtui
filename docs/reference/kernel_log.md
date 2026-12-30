# KernelLog

`KernelLog`: kernel ring buffer (`dmesg`) viewer with boot-offset
timestamps, subsystem tags, and severity filtering.

![KernelLog](../screenshots/kernel_log.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKernelLog(s: *Stage) !void {
    try s.widget(zui.sys.KernelLog{
        .selected = 2,
        .entries = &.{
            .{ .boot_ms = 3_410, .severity = .info, .subsystem = "nvme0", .message = "64 I/O queues online" },
            .{ .boot_ms = 12_880, .severity = .notice, .subsystem = "usb1", .message = "Epson TM-T88 receipt printer" },
            .{ .boot_ms = 84_250, .severity = .warn, .subsystem = "thermal", .message = "package temp 82C, throttling" },
            .{ .boot_ms = 141_900, .severity = .err, .subsystem = "ext4", .message = "journal I/O retry on sda2" },
        },
    });
}
```

## Reference

From [`src/widget/kernel_log.zig`](../../src/widget/kernel_log.zig).

```zig
pub const KernelLog = struct {
    entries: []const KernelEntry = &.{},
    min_severity: KernelSeverity = .info,
    show_timestamps: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "Kernel log is empty",
    focused: bool = true,
    style: Style = .{},
    danger_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    accent_style: Style = Style.default.withFg(.cyan),
    info_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Underlying `entries` index chosen with Enter or double-click, once.
    pub fn takePicked(self: *KernelLog) ?usize;

    /// `f` cycles `min_severity`, `t` toggles timestamps, and Enter picks an entry.
    pub fn handleKey(self: *KernelLog, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *KernelLog, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KernelLog, area: Rect, buf: *Buffer) void;
};

pub const KernelSeverity = enum {
    err,
    warn,
    notice,
    info,

    pub fn rank(self: KernelSeverity) u8;

    pub fn next(self: KernelSeverity) KernelSeverity;
};

pub const KernelEntry = struct {
    boot_ms: u64 = 0,
    severity: KernelSeverity = .info,
    subsystem: []const u8 = "",
    message: []const u8,
};
```
