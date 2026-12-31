# OffCpuFlame

`OffCpuFlame`: blocked/off-CPU wait-time icicle view attributing thread sleep
duration to futex contention, disk I/O, socket waits, and scheduler preemption.

![OffCpuFlame](../screenshots/off_cpu_flame.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOffCpuFlame(s: *Stage) !void {
    try s.widget(zui.dev.OffCpuFlame{
        .title = "Off-CPU Wait: bistro-worker",
        .spans = &.{
            .{ .symbol = "dispatchTicket", .reason = .futex, .depth = 0, .start_pct = 0, .width_pct = 100, .wait_ms = 320 },
            .{ .symbol = "futex_pass_mtx", .reason = .futex, .depth = 1, .start_pct = 0, .width_pct = 48, .wait_ms = 154 },
            .{ .symbol = "fsyncOrderLog", .reason = .disk_io, .depth = 1, .start_pct = 48, .width_pct = 32, .wait_ms = 102 },
            .{ .symbol = "epollPosSocket", .reason = .socket, .depth = 1, .start_pct = 80, .width_pct = 20, .wait_ms = 64 },
        },
    });
}
```

## Reference

From [`src/widget/off_cpu_flame.zig`](../../src/widget/off_cpu_flame.zig).

```zig
pub const OffCpuFlame = struct {
    title: []const u8 = "Off-CPU Wait Icicle",
    spans: []const OffCpuSpanRow = &.{},
    selected: usize = 0,
    zoom_requested: ?usize = null,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No off-CPU wait spans",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    futex_danger_style: Style = Style.default.withFg(.red).withBold(),
    disk_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    socket_info_style: Style = Style.default.withFg(.cyan),
    sched_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn reasonTag(r: OffCpuWaitReason) []const u8;

    pub fn rootBlockedMs(self: OffCpuFlame) u64;

    pub fn takeZoom(self: *OffCpuFlame) ?usize;

    pub fn handleKey(self: *OffCpuFlame, key: Key) bool;

    pub fn handleMouse(self: *OffCpuFlame, event: MouseEvent, area: Rect) bool;

    pub fn render(self: OffCpuFlame, area: Rect, buf: *Buffer) void;
};

pub const OffCpuWaitReason = enum {
    futex,
    disk_io,
    socket,
    scheduler,
};

pub const OffCpuSpanRow = struct {
    symbol: []const u8,
    reason: OffCpuWaitReason = .futex,
    depth: u8 = 0,
    start_pct: u8 = 0,
    width_pct: u8 = 100,
    wait_ms: u32 = 0,
};
```
