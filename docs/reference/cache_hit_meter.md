# CacheHitMeter

`CacheHitMeter`: prompt-cache prefix reuse meter comparing cached hits,
newly written cache tokens, and uncached input tokens.

![CacheHitMeter](../screenshots/cache_hit_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCacheHitMeter(s: *Stage) !void {
    try s.widget(zui.ai.CacheHitMeter{
        .title = "Prompt Prefix Cache",
        .cached_tokens = 34_200,
        .write_tokens = 4_800,
        .uncached_tokens = 5_000,
        .ttl_seconds = 300,
        .saved_usd = 0.68,
        .selected_tier = 0,
    });
}
```

## Reference

From [`src/widget/cache_hit_meter.zig`](../../src/widget/cache_hit_meter.zig).

```zig
pub const CacheHitMeter = struct {
    title: []const u8 = "Prompt Cache",
    cached_tokens: u32 = 0,
    write_tokens: u32 = 0,
    uncached_tokens: u32 = 0,
    ttl_seconds: u32 = 300,
    saved_usd: f64 = 0,
    selected_tier: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    write_accent_style: Style = Style.default.withFg(.cyan),
    miss_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalTokens(self: CacheHitMeter) u64;

    pub fn hitRate(self: CacheHitMeter) f64;

    pub fn handleKey(self: *CacheHitMeter, key: Key) bool;

    pub fn handleMouse(self: *CacheHitMeter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CacheHitMeter, area: Rect, buf: *Buffer) void;
};
```
