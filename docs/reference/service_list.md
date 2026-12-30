# ServiceList

`ServiceList`: programs that the system keeps running, whether they are,
and whether they start by themselves.

![ServiceList](../screenshots/service_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawServiceList(s: *Stage) !void {
    try s.widget(zui.sys.ServiceList{
        .selected = 2,
        .services = &.{
            .{ .name = "kitchen", .description = "Takes orders", .state = .active, .enabled = true, .ms = 1_040_000_000 },
            .{ .name = "menu-photos", .description = "Resizes", .state = .active, .enabled = true, .ms = 4_300_000, .restarts = 3 },
            .{ .name = "receipts", .description = "Prints bills", .state = .failed, .enabled = true, .ms = 610_000, .restarts = 5 },
            .{ .name = "music", .description = "In the bar", .state = .starting, .ms = 2_000 },
            .{ .name = "fax", .description = "Nobody knows", .state = .stopped },
        },
    });
}
```

## Reference

From [`src/widget/service_list.zig`](../../src/widget/service_list.zig).

```zig
pub const ServiceList = struct {
    services: []const Service = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withFg(.green),
    starting_style: Style = Style.default.withFg(.yellow),
    failed_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { start: usize, stop: usize, restart: usize, toggle: usize, open: usize };

    pub fn takeRequest(self: *ServiceList) ?Request;

    /// `s` starts or stops a service, `r` starts it again, `e` changes
    /// whether it starts with the system, and Enter opens it.
    pub fn handleKey(self: *ServiceList, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *ServiceList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ServiceList, area: Rect, buf: *Buffer) void;
};

pub const Service = struct {
    name: []const u8,
    description: []const u8 = "",
    state: enum { active, starting, stopped, failed } = .stopped,
    /// Starts with the system.
    enabled: bool = false,
    /// How long it is in this state.
    ms: ?u64 = null,
    /// How often it was started again.
    restarts: u32 = 0,
};
```
