# TraceWaterfall

`TraceWaterfall`: the spans of a trace below each other, on one time
axis.

![TraceWaterfall](../screenshots/trace_waterfall.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTraceWaterfall(s: *Stage) !void {
    try s.widget(zui.TraceWaterfall{
        .spans = &.{
            .{ .name = "POST /order", .start = 0, .duration = 84_000 },
            .{ .name = "auth", .start = 1_000, .duration = 9_000, .depth = 1 },
            .{ .name = "stock", .start = 11_000, .duration = 31_000, .depth = 1 },
            .{ .name = "select", .start = 13_000, .duration = 26_000, .depth = 2 },
            .{ .name = "print", .start = 44_000, .duration = 22_000, .depth = 1, .failed = true, .detail = "kitchen printer: no paper" },
        },
        .name_width = 14,
        .selected = 4,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/trace_waterfall.zig`](../../src/widget/trace_waterfall.zig).

```zig
pub const TraceWaterfall = struct {
    /// In the order to show them, each after the one it is in.
    spans: []const TraceSpan,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    name_width: u16 = 22,
    indent: u16 = 1,
    /// Rows for the detail of the selected span.
    detail_height: u16 = 1,
    name_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    value_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),
    detail_style: Style = Style.default.withDim(),
    header_style: Style = Style.default.withDim(),

    /// When the last span ends.
    pub fn total(self: *const TraceWaterfall) u64;

    /// Up, Down, paging, Home and End move, and Left goes to the span around
    /// this one. Returns whether the key was consumed.
    pub fn handleKey(self: *TraceWaterfall, key: Key, area: Rect) bool;

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *TraceWaterfall, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TraceWaterfall, area: Rect, buf: *Buffer) void;
};

pub const TraceSpan = struct {
    name: []const u8,
    /// Microseconds since the start of the trace.
    start: u64,
    duration: u64,
    /// How many spans it is within.
    depth: u16 = 0,
    failed: bool = false,
    /// Shown at the bottom when it is selected.
    detail: []const u8 = "",
    style: Style = .{},
};
```
