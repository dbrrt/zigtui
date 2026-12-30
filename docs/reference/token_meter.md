# TokenMeter

`TokenMeter`: how much of a model's context window is used, broken down by
part.

Each part gets its own shade character (`█`, `▓`, `▒`, `░`) so the split
stays clear without colors.

![TokenMeter](../screenshots/token_meter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTokenMeter(s: *Stage) !void {
    try s.widget(zui.ai.TokenMeter{
        .limit = 128_000,
        .parts = &.{
            .{ .label = "sys", .tokens = 12_000 },
            .{ .label = "files", .tokens = 28_000 },
            .{ .label = "chat", .tokens = 18_000 },
            .{ .label = "tools", .tokens = 9_500 },
        },
    });
}
```

## Reference

From [`src/widget/token_meter.zig`](../../src/widget/token_meter.zig).

```zig
pub const TokenMeter = struct {
    title: []const u8 = "Context",
    parts: []const TokenPart = &.{},
    limit: u64 = 128_000,
    /// Percentage at which the warning mark `!` appears.
    warning_pct: u8 = 80,
    show_legend: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    bar_style: Style = Style.default.withFg(.cyan),
    unfilled_style: Style = Style.default.withDim(),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_symbol: []const u8 = "·",

    /// Total tokens across all parts, saturating on overflow.
    pub fn used(self: TokenMeter) u64;

    /// Percentage of `limit` used, capped at 999.
    pub fn percent(self: TokenMeter) u16;

    pub fn render(self: TokenMeter, area: Rect, buf: *Buffer) void;
};

pub const TokenPart = struct {
    label: []const u8,
    tokens: u64,
    /// Single-cell fill glyph; empty picks from `█`, `▓`, `▒`, `░`.
    symbol: []const u8 = "",
    style: ?Style = null,
};
```
