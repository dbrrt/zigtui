# BenchmarkCompare

`BenchmarkCompare`: two runs of the same benchmarks, with how much each
one gained or lost, and whether that is more than noise.

![BenchmarkCompare](../screenshots/benchmark_compare.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBenchmarkCompare(s: *Stage) !void {
    try s.widget(zui.dev.BenchmarkCompare{
        .selected = 1,
        .results = &.{
            .{ .name = "serve one table", .before = 412, .after = 268, .noise = 0.03 },
            .{ .name = "serve all", .before = 8400, .after = 9100, .noise = 0.02 },
            .{ .name = "read menu", .before = 31, .after = 31.4, .noise = 0.04 },
            .{ .name = "split the bill", .before = 6.2, .after = 5.7, .noise = 0.01 },
            .{ .name = "wash up", .before = 950, .after = 948, .noise = 0.05 },
        },
    });
}
```

## Reference

From [`src/widget/benchmark_compare.zig`](../../src/widget/benchmark_compare.zig).

```zig
pub const BenchmarkCompare = struct {
    results: []const BenchmarkResult = &.{},
    unit: []const u8 = "ms",
    /// For throughput and the like.
    more_is_better: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    better_style: Style = Style.default.withFg(.green),
    worse_style: Style = Style.default.withFg(.red),
    same_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Verdict = enum { better, worse, same };

    /// How much `after` differs, as a part of `before`.
    pub fn change(result: BenchmarkResult) f64;

    pub fn verdict(self: BenchmarkCompare, result: BenchmarkResult) Verdict;

    /// The arrow and paging keys move.
    pub fn handleKey(self: *BenchmarkCompare, key: Key, area: Rect) bool;

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *BenchmarkCompare, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BenchmarkCompare, area: Rect, buf: *Buffer) void;
};

pub const BenchmarkResult = struct {
    name: []const u8,
    before: f64,
    after: f64,
    /// How far runs are apart by chance, as a part of the value.
    noise: f64 = 0,
};
```
