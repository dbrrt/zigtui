# LogprobView

`LogprobView`: token-by-token confidence highlight view paired with a
top-K alternative token distribution panel for the cursor token.

![LogprobView](../screenshots/logprob_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLogprobView(s: *Stage) !void {
    try s.widget(zui.ai.LogprobView{
        .title = "Token Confidence",
        .selected = 2,
        .tokens = &.{
            .{ .token = "Poach ", .logprob = -0.04 },
            .{ .token = "at ", .logprob = -0.02 },
            .{
                .token = "82C",
                .logprob = -0.52,
                .alternatives = &.{
                    .{ .token = "82C", .logprob = -0.52 },
                    .{ .token = "85C", .logprob = -1.24 },
                    .{ .token = "78C", .logprob = -2.15 },
                },
            },
            .{ .token = " for ", .logprob = -0.05 },
            .{ .token = "14m.", .logprob = -0.34 },
        },
    });
}
```

## Reference

From [`src/widget/logprob_view.zig`](../../src/widget/logprob_view.zig).

```zig
pub const LogprobView = struct {
    title: []const u8 = "Token Logprobs",
    tokens: []const TokenLogprob = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No token logprobs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_success_style: Style = Style.default.withFg(.green),
    mid_warning_style: Style = Style.default.withFg(.yellow),
    low_danger_style: Style = Style.default.withFg(.red).withBold(),
    alt_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn probability(lp: f64) f64;

    pub fn meanProbability(self: LogprobView) f64;

    pub fn handleKey(self: *LogprobView, key: Key) bool;

    pub fn handleMouse(self: *LogprobView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LogprobView, area: Rect, buf: *Buffer) void;
};

pub const TokenCandidate = struct {
    token: []const u8,
    logprob: f64,
};

pub const TokenLogprob = struct {
    token: []const u8,
    logprob: f64,
    alternatives: []const TokenCandidate = &.{},
};
```
