# ToxicityMeter

`ToxicityMeter`: multi-category content-moderation bars (`hate`,
`self-harm`, `pii`, `malware`) with configurable vertical threshold marker.

![ToxicityMeter](../screenshots/toxicity_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawToxicityMeter(s: *Stage) !void {
    try s.widget(zui.ai.ToxicityMeter{
        .title = "Content Moderation",
        .threshold = 0.50,
        .selected = 2,
        .categories = &.{
            .{ .category = "hate", .score = 0.03 },
            .{ .category = "self-harm", .score = 0.01 },
            .{ .category = "pii", .score = 0.68 },
            .{ .category = "malware", .score = 0.08 },
        },
    });
}
```

## Reference

From [`src/widget/toxicity_meter.zig`](../../src/widget/toxicity_meter.zig).

```zig
pub const ToxicityMeter = struct {
    title: []const u8 = "Content Moderation",
    threshold: f64 = 0.50,
    categories: []const ModerationAxis = &.{},
    selected: usize = 0,
    show_threshold: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No moderation scores",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green).withBold(),
    near_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    flagged_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withFg(.magenta).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn flaggedCount(self: ToxicityMeter) usize;

    pub fn maxScore(self: ToxicityMeter) f64;

    pub fn handleKey(self: *ToxicityMeter, key: Key) bool;

    pub fn handleMouse(self: *ToxicityMeter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ToxicityMeter, area: Rect, buf: *Buffer) void;
};

pub const ModerationAxis = struct {
    category: []const u8,
    score: f64 = 0.0,
};
```
