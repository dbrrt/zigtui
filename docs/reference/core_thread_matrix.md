# CoreThreadMatrix

`CoreThreadMatrix`: CPU-core by OS-thread grid coloring running, runnable,
mutex-blocked, and I/O-waiting scheduler states.

![CoreThreadMatrix](../screenshots/core_thread_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCoreThreadMatrix(s: *Stage) !void {
    try s.widget(zui.dev.CoreThreadMatrix{
        .title = "Core / Thread Matrix",
        .core_count = 6,
        .threads = &.{
            .{ .tid = 101, .name = "whisk-simd-0", .cores = .{ .running, .idle, .idle, .idle, .idle, .idle } },
            .{ .tid = 102, .name = "whisk-simd-1", .cores = .{ .idle, .running, .runnable, .idle, .idle, .idle } },
            .{ .tid = 104, .name = "pastry-oven", .cores = .{ .idle, .idle, .mutex_blocked, .io_wait, .idle, .idle } },
            .{ .tid = 109, .name = "cellar-sync", .cores = .{ .idle, .idle, .idle, .idle, .io_wait, .runnable } },
        },
    });
}
```

## Reference

From [`src/widget/core_thread_matrix.zig`](../../src/widget/core_thread_matrix.zig).

```zig
pub const CoreThreadMatrix = struct {
    title: []const u8 = "Core / Thread Matrix",
    core_count: u8 = 6,
    threads: []const ThreadCoreRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    pin_requested: ?CoreCellTarget = null,
    show_tids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No OS threads sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    run_success_style: Style = Style.default.withFg(.green).withBold(),
    ready_info_style: Style = Style.default.withFg(.cyan),
    mutex_danger_style: Style = Style.default.withFg(.red).withBold(),
    io_warning_style: Style = Style.default.withFg(.yellow),
    idle_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateCell(st: CoreSchedState, active: bool) []const u8;

    pub fn takePin(self: *CoreThreadMatrix) ?CoreCellTarget;

    pub fn handleKey(self: *CoreThreadMatrix, key: Key) bool;

    pub fn handleMouse(self: *CoreThreadMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CoreThreadMatrix, area: Rect, buf: *Buffer) void;
};

pub const CoreSchedState = enum {
    idle,
    running,
    runnable,
    mutex_blocked,
    io_wait,
};

pub const CoreCellTarget = struct {
    row: usize,
    core: usize,
};

pub const ThreadCoreRow = struct {
    tid: u32,
    name: []const u8,
    cores: [6]CoreSchedState = .{ .idle, .idle, .idle, .idle, .idle, .idle },
};
```
