# ProfilerList

`ProfilerList`: hot functions from a CPU profile with self and inclusive
sample percentages, an inline share bar, and `s` or Tab to switch metrics.

![ProfilerList](../screenshots/profiler_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProfilerList(s: *Stage) !void {
    try s.widget(zui.dev.ProfilerList{
        .total_samples = 2_400,
        .selected = 0,
        .symbols = &.{
            .{ .name = "simmerBroth", .module = "kitchen", .self_samples = 1_080, .total_samples = 1_920 },
            .{ .name = "matchFuzzyDish", .module = "search", .self_samples = 540, .total_samples = 780 },
            .{ .name = "encodeReceipt", .module = "printer", .self_samples = 360, .total_samples = 420 },
            .{ .name = "flushSocket", .module = "net", .self_samples = 210, .total_samples = 210 },
        },
    });
}
```

## Reference

From [`src/widget/profiler_list.zig`](../../src/widget/profiler_list.zig).

```zig
pub const ProfilerList = struct {
    symbols: []const ProfileSymbol = &.{},
    /// Total profile samples; when zero, derived from the symbols.
    total_samples: u64 = 0,
    metric: enum { self, total } = .self,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    hot_style: Style = Style.default.withFg(.red).withBold(),
    bar_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Function the user asked to jump to, once.
    pub fn takePicked(self: *ProfilerList) ?usize;

    /// Tab or `s` switches the bar metric between self and total samples, and
    /// Enter picks the selected function.
    pub fn handleKey(self: *ProfilerList, key: Key, area: Rect) bool;

    /// Clicking the header switches metric, a double click picks a function,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *ProfilerList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProfilerList, area: Rect, buf: *Buffer) void;
};

pub const ProfileSymbol = struct {
    name: []const u8,
    module: []const u8 = "",
    self_samples: u64 = 0,
    total_samples: u64 = 0,
};
```
