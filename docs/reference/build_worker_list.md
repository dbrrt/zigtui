# BuildWorkerList

`BuildWorkerList`: distributed compile and CI worker pool showing active
target, CPU load `%`, OS/arch triple, and pending queue depth.

![BuildWorkerList](../screenshots/build_worker_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBuildWorkerList(s: *Stage) !void {
    try s.widget(zui.dev.BuildWorkerList{
        .pool_name = "CI Pool: bistro-farm",
        .workers = &.{
            .{ .worker_id = "wk-eu1", .os_triple = "x86_64-lnx", .active_target = "libsauce", .cpu_pct = 86, .queue_depth = 3, .state = .compiling },
            .{ .worker_id = "wk-mac", .os_triple = "arm64-mac", .active_target = "bistro-tui", .cpu_pct = 97, .queue_depth = 12, .state = .overloaded },
            .{ .worker_id = "wk-us2", .os_triple = "arm64-lnx", .active_target = "-", .cpu_pct = 4, .queue_depth = 0, .state = .idle },
            .{ .worker_id = "wk-win", .os_triple = "x86_64-win", .active_target = "timeout", .cpu_pct = 0, .queue_depth = 5, .state = .offline },
        },
    });
}
```

## Reference

From [`src/widget/build_worker_list.zig`](../../src/widget/build_worker_list.zig).

```zig
pub const BuildWorkerList = struct {
    pool_name: []const u8 = "CI Build Workers",
    workers: []const BuildWorkerRow = &.{},
    selected: usize = 0,
    drain_requested: ?usize = null,
    show_triples: bool = true,
    show_queues: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No build workers online",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    busy_info_style: Style = Style.default.withFg(.cyan).withBold(),
    idle_success_style: Style = Style.default.withFg(.green),
    hot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(s: WorkerPoolState) []const u8;

    pub fn totalQueued(self: BuildWorkerList) u64;

    pub fn takeDrain(self: *BuildWorkerList) ?usize;

    pub fn handleKey(self: *BuildWorkerList, key: Key) bool;

    pub fn handleMouse(self: *BuildWorkerList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BuildWorkerList, area: Rect, buf: *Buffer) void;
};

pub const WorkerPoolState = enum {
    compiling,
    idle,
    overloaded,
    offline,
};

pub const BuildWorkerRow = struct {
    worker_id: []const u8,
    os_triple: []const u8,
    active_target: []const u8 = "-",
    cpu_pct: u8 = 0,
    queue_depth: u16 = 0,
    state: WorkerPoolState = .idle,
};
```
