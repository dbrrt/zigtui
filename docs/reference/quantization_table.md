# QuantizationTable

`QuantizationTable`: precision comparison grid (`BF16`, `FP16`, `Q8_0`,
`Q4_K_M`) trading off VRAM footprint, generation tok/s, and perplexity.

![QuantizationTable](../screenshots/quantization_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQuantizationTable(s: *Stage) !void {
    try s.widget(zui.ai.QuantizationTable{
        .title = "Quantization Tradeoffs",
        .selected = 2,
        .variants = &.{
            .{ .format_name = "BF16", .bits_per_weight = 16.0, .vram_gb = 16.4, .tok_per_sec = 42.0, .perplexity = 5.41 },
            .{ .format_name = "Q8_0", .bits_per_weight = 8.5, .vram_gb = 8.9, .tok_per_sec = 74.5, .perplexity = 5.43 },
            .{ .format_name = "Q5_K_M", .bits_per_weight = 5.7, .vram_gb = 6.1, .tok_per_sec = 102.0, .perplexity = 5.48, .recommended = true },
            .{ .format_name = "Q4_K_M", .bits_per_weight = 4.8, .vram_gb = 5.2, .tok_per_sec = 118.0, .perplexity = 5.56 },
        },
    });
}
```

## Reference

From [`src/widget/quantization_table.zig`](../../src/widget/quantization_table.zig).

```zig
pub const QuantizationTable = struct {
    title: []const u8 = "Quantization Tradeoffs",
    variants: []const QuantVariant = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No quantization variants",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    rec_success_style: Style = Style.default.withFg(.green).withBold(),
    speed_info_style: Style = Style.default.withFg(.cyan),
    vram_accent_style: Style = Style.default.withFg(.magenta),
    ppl_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn fastestIndex(self: QuantizationTable) ?usize;

    pub fn handleKey(self: *QuantizationTable, key: Key) bool;

    pub fn handleMouse(self: *QuantizationTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QuantizationTable, area: Rect, buf: *Buffer) void;
};

pub const QuantVariant = struct {
    format_name: []const u8,
    bits_per_weight: f64 = 16.0,
    vram_gb: f64 = 0.0,
    tok_per_sec: f64 = 0.0,
    perplexity: f64 = 0.0,
    recommended: bool = false,
};
```
