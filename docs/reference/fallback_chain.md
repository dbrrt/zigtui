# FallbackChain

`FallbackChain`: ordered provider failover pipeline (`primary -> backup -> local`)
displaying circuit-breaker state, active traffic routing, and latency.

![FallbackChain](../screenshots/fallback_chain.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFallbackChain(s: *Stage) !void {
    try s.widget(zui.ai.FallbackChain{
        .title = "Failover Chain",
        .selected = 1,
        .providers = &.{
            .{ .name = "Anthropic", .model = "sonnet-4-5", .circuit = .open, .latency_ms = 2400, .active = false },
            .{ .name = "Bedrock", .model = "sonnet-4-5", .circuit = .closed, .latency_ms = 430, .active = true },
            .{ .name = "OpenAI", .model = "gpt-5", .circuit = .half_open, .latency_ms = 890, .active = false },
            .{ .name = "Local vLLM", .model = "qwen2-14b", .circuit = .closed, .latency_ms = 190, .active = false },
        },
    });
}
```

## Reference

From [`src/widget/fallback_chain.zig`](../../src/widget/fallback_chain.zig).

```zig
pub const FallbackChain = struct {
    title: []const u8 = "Failover Chain",
    providers: []const FallbackProvider = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No failover providers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    closed_success_style: Style = Style.default.withFg(.green).withBold(),
    half_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    open_danger_style: Style = Style.default.withFg(.red).withBold(),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthyCount(self: FallbackChain) usize;

    pub fn activeIndex(self: FallbackChain) ?usize;

    pub fn circuitBadge(c: CircuitState) []const u8;

    pub fn handleKey(self: *FallbackChain, key: Key) bool;

    pub fn handleMouse(self: *FallbackChain, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FallbackChain, area: Rect, buf: *Buffer) void;
};

pub const CircuitState = enum {
    closed,
    half_open,
    open,
};

pub const FallbackProvider = struct {
    name: []const u8,
    model: []const u8 = "",
    circuit: CircuitState = .closed,
    latency_ms: u32 = 0,
    active: bool = false,
};
```
