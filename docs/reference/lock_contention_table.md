# LockContentionTable

`LockContentionTable`: mutex, rwlock, and spinlock contention table ranking
wait time, acquisition count, max hold duration, and top waiter thread.

![LockContentionTable](../screenshots/lock_contention_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLockContentionTable(s: *Stage) !void {
    try s.widget(zui.dev.LockContentionTable{
        .title = "Lock Contention: bistro",
        .locks = &.{
            .{ .lock_name = "pass_queue_mtx", .kind = .mutex, .wait_ms = 184, .acquisitions = 960, .max_hold_us = 920, .top_waiter = "oven-2" },
            .{ .lock_name = "sauce_pool_spn", .kind = .spinlock, .wait_ms = 64, .acquisitions = 8400, .max_hold_us = 110, .top_waiter = "prep-1" },
            .{ .lock_name = "menu_cache_rw", .kind = .rwlock, .wait_ms = 11, .acquisitions = 5100, .max_hold_us = 75, .top_waiter = "host-0" },
            .{ .lock_name = "timer_wheel_mtx", .kind = .mutex, .wait_ms = 4, .acquisitions = 1200, .max_hold_us = 32, .top_waiter = "cron-0" },
        },
    });
}
```

## Reference

From [`src/widget/lock_contention_table.zig`](../../src/widget/lock_contention_table.zig).

```zig
pub const LockContentionTable = struct {
    title: []const u8 = "Lock Contention",
    locks: []const LockContentionRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_waiters: bool = true,
    show_hold_max: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lock contention sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_danger_style: Style = Style.default.withFg(.red).withBold(),
    med_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    low_success_style: Style = Style.default.withFg(.green),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: LockKind) []const u8;

    pub fn totalWaitMs(self: LockContentionTable) u64;

    pub fn takeInspect(self: *LockContentionTable) ?usize;

    pub fn handleKey(self: *LockContentionTable, key: Key) bool;

    pub fn handleMouse(self: *LockContentionTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LockContentionTable, area: Rect, buf: *Buffer) void;
};

pub const LockKind = enum {
    mutex,
    rwlock,
    spinlock,
};

pub const LockContentionRow = struct {
    lock_name: []const u8,
    kind: LockKind = .mutex,
    wait_ms: u32 = 0,
    acquisitions: u32 = 0,
    max_hold_us: u32 = 0,
    top_waiter: []const u8 = "",
};
```
