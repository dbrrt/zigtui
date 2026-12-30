# ConsumerGroups

`ConsumerGroups`: stream or Kafka consumer groups with member and partition
counts, rebalance state, lag bars, and offset-reset requests.

![ConsumerGroups](../screenshots/consumer_groups.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConsumerGroups(s: *Stage) !void {
    try s.widget(zui.db.ConsumerGroups{
        .lag_warn = 500,
        .selected = 1,
        .groups = &.{
            .{ .name = "kitchen-screen", .topic = "orders.placed", .state = .stable, .members = 4, .partitions = 12, .lag = 18 },
            .{ .name = "receipt-archive", .topic = "orders.closed", .state = .rebalancing, .members = 2, .partitions = 12, .lag = 1_840 },
            .{ .name = "loyalty-ledger", .topic = "guests.points", .state = .stable, .members = 3, .partitions = 6, .lag = 95 },
            .{ .name = "nightly-export", .topic = "orders.closed", .state = .empty, .members = 0, .partitions = 12, .lag = 6_400 },
        },
    });
}
```

## Reference

From [`src/widget/consumer_groups.zig`](../../src/widget/consumer_groups.zig).

```zig
pub const ConsumerGroups = struct {
    groups: []const ConsumerGroup = &.{},
    lag_warn: u64 = 1_000,
    show_bars: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No consumer groups",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: ConsumerGroupAction, index: usize };

    /// Pending `.inspect` or `.reset` request on a group, once.
    pub fn takeRequest(self: *ConsumerGroups) ?Request;

    /// Enter inspects the selected group; `r` requests an offset reset.
    pub fn handleKey(self: *ConsumerGroups, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ConsumerGroups, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConsumerGroups, area: Rect, buf: *Buffer) void;
};

pub const ConsumerGroupState = enum { stable, rebalancing, empty, dead };

pub const ConsumerGroupAction = enum { inspect, reset };

pub const ConsumerGroup = struct {
    name: []const u8,
    topic: []const u8 = "",
    state: ConsumerGroupState = .stable,
    members: u16 = 0,
    partitions: u16 = 0,
    lag: u64 = 0,
};
```
