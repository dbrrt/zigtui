# PoolMeter

`PoolMeter`: connection pools with busy and idle slots, their limit, and
any callers waiting for one.

![PoolMeter](../screenshots/pool_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPoolMeter(s: *Stage) !void {
    try s.widget(zui.db.PoolMeter{
        .selected = 1,
        .pools = &.{
            .{ .name = "orders-rw", .active = 6, .idle = 4, .max = 12 },
            .{ .name = "reports-ro", .active = 8, .waiting = 3, .max = 8, .wait_ms = 340 },
            .{ .name = "sessions", .active = 2, .idle = 14, .max = 20 },
            .{ .name = "search", .active = 5, .idle = 1, .max = 8 },
        },
    });
}
```

## Reference

From [`src/widget/pool_meter.zig`](../../src/widget/pool_meter.zig).

```zig
pub const PoolMeter = struct {
    pools: []const PoolStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    bar_width: u16 = 10,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.green),
    unfilled_style: Style = Style.default.withDim(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, drain: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *PoolMeter) ?Request;

    /// Enter inspects a pool, and `d` asks to close its idle connections.
    pub fn handleKey(self: *PoolMeter, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *PoolMeter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PoolMeter, area: Rect, buf: *Buffer) void;
};

pub const PoolStat = struct {
    name: []const u8,
    active: u32 = 0,
    idle: u32 = 0,
    waiting: u32 = 0,
    max: u32 = 10,
    wait_ms: u64 = 0,
};
```
