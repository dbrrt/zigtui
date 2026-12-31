# ModelRouterCard

`ModelRouterCard`: intent-based routing table showing classifier intent rule,
target tier model, eval win rate, and relative cost savings.

![ModelRouterCard](../screenshots/model_router_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawModelRouterCard(s: *Stage) !void {
    try s.widget(zui.ai.ModelRouterCard{
        .title = "Intent Model Router",
        .selected = 0,
        .rules = &.{
            .{ .intent = "unit_conversion", .target_model = "haiku-4-5", .win_rate_pct = 98.2, .cost_saved_pct = 86.0, .requests = 1420 },
            .{ .intent = "wine_pairing", .target_model = "sonnet-4-5", .win_rate_pct = 93.5, .cost_saved_pct = 54.0, .requests = 680 },
            .{ .intent = "prep_schedule", .target_model = "gpt-5-mini", .win_rate_pct = 91.0, .cost_saved_pct = 72.0, .requests = 510 },
            .{ .intent = "costing_audit", .target_model = "opus-4", .win_rate_pct = 96.8, .cost_saved_pct = 12.0, .requests = 210 },
        },
    });
}
```

## Reference

From [`src/widget/model_router_card.zig`](../../src/widget/model_router_card.zig).

```zig
pub const ModelRouterCard = struct {
    title: []const u8 = "Intent Model Router",
    rules: []const RouterRule = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No model routing rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    model_info_style: Style = Style.default.withFg(.cyan).withBold(),
    saved_success_style: Style = Style.default.withFg(.green).withBold(),
    win_accent_style: Style = Style.default.withFg(.magenta),
    low_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalRequests(self: ModelRouterCard) u64;

    pub fn meanSavedPct(self: ModelRouterCard) f64;

    pub fn handleKey(self: *ModelRouterCard, key: Key) bool;

    pub fn handleMouse(self: *ModelRouterCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ModelRouterCard, area: Rect, buf: *Buffer) void;
};

pub const RouterRule = struct {
    intent: []const u8,
    target_model: []const u8,
    win_rate_pct: f64 = 0.0,
    cost_saved_pct: f64 = 0.0,
    requests: u32 = 0,
};
```
