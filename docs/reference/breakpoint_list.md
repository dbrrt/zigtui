# BreakpointList

`BreakpointList`: where a debugger stops, under which condition and how
often it did.

![BreakpointList](../screenshots/breakpoint_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBreakpointList(s: *Stage) !void {
    const points = try s.once([_]zui.dev.Breakpoint{
        .{ .place = "src/orders.zig:31", .hits = 12 },
        .{ .place = "src/orders.zig:88", .condition = "order.table == 7", .hits = 1 },
        .{ .place = "src/kitchen.zig:14", .enabled = false },
        .{ .place = "src/menu.zig:9", .set = false },
    });
    try s.widget(zui.dev.BreakpointList{ .points = points, .selected = 1 });
}
```

## Reference

From [`src/widget/breakpoint_list.zig`](../../src/widget/breakpoint_list.zig).

```zig
pub const BreakpointList = struct {
    /// Turned on and off in place.
    points: []Breakpoint = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    enabled_style: Style = Style.default.withFg(.red),
    disabled_style: Style = Style.default.withDim(),
    condition_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { toggled: usize, toggled_all, edit: usize, remove: usize, open: usize };

    /// What was done or asked for, once.
    pub fn takeRequest(self: *BreakpointList) ?Request;

    /// Space turns one on or off and `a` all, `e` asks for a condition,
    /// Delete removes one and Enter goes to the code.
    pub fn handleKey(self: *BreakpointList, key: Key, area: Rect) bool;

    /// A click on the dot turns one on or off, and a double click goes to
    /// the code.
    pub fn handleMouse(self: *BreakpointList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BreakpointList, area: Rect, buf: *Buffer) void;
};

pub const Breakpoint = struct {
    /// Such as `src/orders.zig:31`.
    place: []const u8,
    enabled: bool = true,
    condition: []const u8 = "",
    hits: u64 = 0,
    /// False when the debugger could not set it.
    set: bool = true,
};
```
