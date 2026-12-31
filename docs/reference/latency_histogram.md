# LatencyHistogram

`LatencyHistogram`: TTFT and end-to-end turn latency distribution comparing
`p50`, `p95`, and `p99` percentiles across candidate models.

![LatencyHistogram](../screenshots/latency_histogram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLatencyHistogram(s: *Stage) !void {
    try s.widget(zui.ai.LatencyHistogram{
        .title = "Turn Latency Distribution",
        .selected = 0,
        .models = &.{
            .{ .model = "haiku-4-5", .ttft_ms = 120, .p50_ms = 340, .p95_ms = 610, .p99_ms = 890 },
            .{ .model = "sonnet-4-5", .ttft_ms = 240, .p50_ms = 680, .p95_ms = 1240, .p99_ms = 1720 },
            .{ .model = "gpt-5-mini", .ttft_ms = 180, .p50_ms = 510, .p95_ms = 980, .p99_ms = 1410 },
            .{ .model = "opus-4", .ttft_ms = 410, .p50_ms = 1150, .p95_ms = 2090, .p99_ms = 2850 },
        },
    });
}
```

## Reference

From [`src/widget/latency_histogram.zig`](../../src/widget/latency_histogram.zig).

```zig
pub const LatencyHistogram = struct {
    title: []const u8 = "Turn Latency Distribution",
    models: []const ModelLatencyRow = &.{},
    selected: usize = 0,
    show_ttft: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No model latency profiles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ttft_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    p50_success_style: Style = Style.default.withFg(.green),
    p95_warning_style: Style = Style.default.withFg(.yellow),
    p99_danger_style: Style = Style.default.withFg(.red),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn maxP99(self: LatencyHistogram) u32;

    pub fn fastestModel(self: LatencyHistogram) ?[]const u8;

    pub fn handleKey(self: *LatencyHistogram, key: Key) bool;

    pub fn handleMouse(self: *LatencyHistogram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LatencyHistogram, area: Rect, buf: *Buffer) void;
};

pub const ModelLatencyRow = struct {
    model: []const u8,
    ttft_ms: u32 = 0,
    p50_ms: u32,
    p95_ms: u32,
    p99_ms: u32,
};
```
