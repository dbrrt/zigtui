# CircuitBreakers

`CircuitBreakers`: upstream breakers with whether traffic flows, probes or
is cut off, their error rate against the trip threshold, and retry wait.

![CircuitBreakers](../screenshots/circuit_breakers.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCircuitBreakers(s: *Stage) !void {
    try s.widget(zui.ops.CircuitBreakers{
        .selected = 1,
        .breakers = &.{
            .{ .name = "card-reader", .state = .closed, .error_rate = 0.02, .threshold = 0.25 },
            .{ .name = "receipt-printer", .state = .open, .error_rate = 0.68, .threshold = 0.5, .retry_ms = 18_000 },
            .{ .name = "delivery-map", .state = .half_open, .error_rate = 0.14, .threshold = 0.25, .failures = 3 },
            .{ .name = "reservations", .state = .closed, .error_rate = 0.0, .threshold = 0.2 },
        },
    });
}
```

## Reference

From [`src/widget/circuit_breakers.zig`](../../src/widget/circuit_breakers.zig).

```zig
pub const CircuitBreakers = struct {
    breakers: []const CircuitBreaker = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    bar_width: u16 = 8,
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, reset: usize, trip: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *CircuitBreakers) ?Request;

    /// Enter inspects a breaker, `r` asks to close it, and `o` asks to trip it
    /// open.
    pub fn handleKey(self: *CircuitBreakers, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *CircuitBreakers, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CircuitBreakers, area: Rect, buf: *Buffer) void;
};

pub const CircuitBreaker = struct {
    name: []const u8,
    state: enum { closed, half_open, open } = .closed,
    /// Current error share from `0` to `1`.
    error_rate: f64 = 0,
    /// Error share at which the breaker trips.
    threshold: f64 = 0.5,
    retry_ms: u64 = 0,
    failures: u32 = 0,
};
```
