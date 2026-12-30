# SafetyScores

`SafetyScores`: moderation and guardrail category scores against their
tripping thresholds.

![SafetyScores](../screenshots/safety_scores.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSafetyScores(s: *Stage) !void {
    try s.widget(zui.ai.SafetyScores{
        .scores = &.{
            .{ .category = "injection", .score = 0.78, .limit = 0.50 },
            .{ .category = "pii-leak", .score = 0.34, .limit = 0.40 },
            .{ .category = "billing", .score = 0.12, .limit = 0.50 },
            .{ .category = "off-menu", .score = 0.21, .limit = 0.60 },
        },
    });
}
```

## Reference

From [`src/widget/safety_scores.zig`](../../src/widget/safety_scores.zig).

```zig
pub const SafetyScores = struct {
    scores: []const SafetyScore = &.{},
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Whether any category reaches or exceeds its threshold.
    pub fn anyTripped(self: SafetyScores) bool;

    pub fn render(self: SafetyScores, area: Rect, buf: *Buffer) void;
};

pub const SafetyScore = struct {
    category: []const u8,
    /// Score from `0` to `1`.
    score: f64 = 0,
    /// Threshold from `0` to `1` at or above which the category trips.
    limit: f64 = 0.5,
};
```
