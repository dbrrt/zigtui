# StopReasonBadge

`StopReasonBadge`: turn termination card displaying the model stop reason
(`end_turn`, `max_tokens`, `tool_use`, `stop_sequence`, `refusal`), output
budget fill bar, latency, and stop detail.

![StopReasonBadge](../screenshots/stop_reason_badge.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStopReasonBadge(s: *Stage) !void {
    try s.widget(zui.ai.StopReasonBadge{
        .title = "Turn Stop",
        .reason = .tool_use,
        .detail = "tool: check_cellar_vintage(\"Chablis\", 2021)",
        .output_tokens = 684,
        .limit_tokens = 2048,
        .latency_ms = 790,
    });
}
```

## Reference

From [`src/widget/stop_reason_badge.zig`](../../src/widget/stop_reason_badge.zig).

```zig
pub const StopReasonBadge = struct {
    title: []const u8 = "Turn Termination",
    reason: StopReason = .end_turn,
    detail: []const u8 = "",
    output_tokens: u32 = 0,
    limit_tokens: u32 = 4096,
    latency_ms: u32 = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    trunc_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    tool_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    seq_info_style: Style = Style.default.withFg(.magenta).withBold(),
    refusal_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn reasonLabel(r: StopReason) []const u8;

    pub fn defaultDetail(r: StopReason) []const u8;

    pub fn handleKey(self: *StopReasonBadge, key: Key) bool;

    pub fn handleMouse(self: *StopReasonBadge, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StopReasonBadge, area: Rect, buf: *Buffer) void;
};

pub const StopReason = enum {
    end_turn,
    max_tokens,
    tool_use,
    stop_sequence,
    refusal,
};
```
