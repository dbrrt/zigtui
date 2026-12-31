# ProviderHealth

`ProviderHealth`: multi-provider API status matrix (`Anthropic`, `OpenAI`,
`Bedrock`, `Local`) displaying operational state, error rate, and RPM.

![ProviderHealth](../screenshots/provider_health.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProviderHealth(s: *Stage) !void {
    try s.widget(zui.ai.ProviderHealth{
        .title = "Provider Health Matrix",
        .selected = 0,
        .providers = &.{
            .{ .name = "Anthropic", .status = .operational, .error_rate_pct = 0.2, .rpm = 840, .p95_ms = 620 },
            .{ .name = "OpenAI", .status = .degraded, .error_rate_pct = 3.4, .rpm = 510, .p95_ms = 1480 },
            .{ .name = "Bedrock", .status = .operational, .error_rate_pct = 0.1, .rpm = 690, .p95_ms = 490 },
            .{ .name = "Local vLLM", .status = .operational, .error_rate_pct = 0.0, .rpm = 1220, .p95_ms = 210 },
        },
    });
}
```

## Reference

From [`src/widget/provider_health.zig`](../../src/widget/provider_health.zig).

```zig
pub const ProviderHealth = struct {
    title: []const u8 = "Provider Health Matrix",
    providers: []const ProviderRow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No inference providers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green).withBold(),
    deg_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    rpm_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn operationalCount(self: ProviderHealth) usize;

    pub fn totalRpm(self: ProviderHealth) u64;

    pub fn statusBadge(s: ProviderStatus) []const u8;

    pub fn handleKey(self: *ProviderHealth, key: Key) bool;

    pub fn handleMouse(self: *ProviderHealth, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProviderHealth, area: Rect, buf: *Buffer) void;
};

pub const ProviderStatus = enum {
    operational,
    degraded,
    outage,
};

pub const ProviderRow = struct {
    name: []const u8,
    status: ProviderStatus = .operational,
    error_rate_pct: f64 = 0.0,
    rpm: u32 = 0,
    p95_ms: u32 = 0,
};
```
