# TraceTimeline

`TraceTimeline`: language-model turn waterfall splitting queue wait, time
to first token, reasoning, tool execution, and streaming output.

![TraceTimeline](../screenshots/trace_timeline.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTraceTimeline(s: *Stage) !void {
    try s.widget(zui.ai.TraceTimeline{
        .total_ms = 1_850,
        .selected = 2,
        .spans = &.{
            .{ .name = "queue", .kind = .queue, .start_ms = 0, .duration_ms = 90 },
            .{ .name = "ttft", .kind = .ttft, .start_ms = 90, .duration_ms = 210 },
            .{ .name = "plan pairing", .kind = .thinking, .depth = 1, .start_ms = 300, .duration_ms = 520, .tokens = 380 },
            .{ .name = "checkStock", .kind = .tool, .depth = 1, .start_ms = 820, .duration_ms = 410 },
            .{ .name = "stream reply", .kind = .stream, .depth = 1, .start_ms = 1_230, .duration_ms = 620, .tokens = 245 },
        },
    });
}
```

## Reference

From [`src/widget/trace_timeline.zig`](../../src/widget/trace_timeline.zig).

```zig
pub const TraceTimeline = struct {
    spans: []const AiTraceSpan = &.{},
    /// Total turn duration in milliseconds; inferred from spans when `0`.
    total_ms: u64 = 0,
    show_tokens: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No trace spans",
    focused: bool = true,
    style: Style = .{},
    ttft_info_style: Style = Style.default.withFg(.cyan),
    thinking_accent_style: Style = Style.default.withFg(.magenta),
    tool_warning_style: Style = Style.default.withFg(.yellow),
    stream_success_style: Style = Style.default.withFg(.green),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Span index chosen with Enter or double-click, once.
    pub fn takePicked(self: *TraceTimeline) ?usize;

    /// End timestamp of the turn across all spans.
    pub fn turnDurationMs(self: TraceTimeline) u64;

    pub fn handleKey(self: *TraceTimeline, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *TraceTimeline, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TraceTimeline, area: Rect, buf: *Buffer) void;
};

pub const AiSpanKind = enum { queue, ttft, thinking, tool, stream };

pub const AiTraceSpan = struct {
    name: []const u8,
    kind: AiSpanKind = .tool,
    depth: u8 = 0,
    start_ms: u64 = 0,
    duration_ms: u64 = 0,
    tokens: u32 = 0,
    failed: bool = false,
};
```
