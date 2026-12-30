# RouteTrace

`RouteTrace`: the way to a host, hop by hop, with the range of the times
and the packets that got lost.

![RouteTrace](../screenshots/route_trace.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRouteTrace(s: *Stage) !void {
    try s.widget(zui.net.RouteTrace{
        .selected = 3,
        .hops = &.{
            .{ .host = "gateway", .best = 0.4, .mean = 0.6, .worst = 1.9 },
            .{ .host = "10.20.0.1", .best = 3.1, .mean = 4.0, .worst = 7.2 },
            .{},
            .{ .host = "core.example.net", .best = 9.8, .mean = 14.1, .worst = 38, .loss = 0.08 },
            .{ .host = "edge.example.net", .best = 11.2, .mean = 12.6, .worst = 19 },
            .{ .host = "menu.example.com", .best = 11.9, .mean = 13.3, .worst = 21 },
        },
    });
}
```

## Reference

From [`src/widget/route_trace.zig`](../../src/widget/route_trace.zig).

```zig
pub const RouteTrace = struct {
    hops: []const Hop = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    range_style: Style = Style.default.withFg(.blue),
    mean_style: Style = Style.default.withFg(.green),
    loss_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *RouteTrace, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *RouteTrace, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RouteTrace, area: Rect, buf: *Buffer) void;
};

pub const Hop = struct {
    /// Empty when it did not answer.
    host: []const u8 = "",
    /// Round trips in milliseconds.
    best: f64 = 0,
    mean: f64 = 0,
    worst: f64 = 0,
    /// The part that got lost, 0 to 1.
    loss: f64 = 0,
};
```
