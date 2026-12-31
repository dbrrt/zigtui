# TokenStreamView

`TokenStreamView`: live token-chunk inspector revealing token boundaries,
vocabulary IDs, visible byte escapes, and generation cadence (`tok/s`).

![TokenStreamView](../screenshots/token_stream_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTokenStreamView(s: *Stage) !void {
    try s.widget(zui.ai.TokenStreamView{
        .title = "Token Stream",
        .tokens_per_sec = 86.4,
        .selected = 2,
        .tokens = &.{
            .{ .id = 128000, .piece = "<|bos|>", .latency_ms = 24.0, .special = true },
            .{ .id = 9412, .piece = "Deglaze", .latency_ms = 11.4 },
            .{ .id = 3180, .piece = " with", .latency_ms = 11.2 },
            .{ .id = 18421, .piece = " white", .latency_ms = 11.6 },
            .{ .id = 12508, .piece = " wine\n", .latency_ms = 11.5 },
        },
    });
}
```

## Reference

From [`src/widget/token_stream_view.zig`](../../src/widget/token_stream_view.zig).

```zig
pub const TokenStreamView = struct {
    title: []const u8 = "Token Stream",
    tokens_per_sec: f64 = 0,
    tokens: []const StreamToken = &.{},
    selected: usize = 0,
    show_ids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No streamed tokens",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    boundary_accent_style: Style = Style.default.withFg(.cyan),
    special_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn escapePiece(piece: []const u8, out: []u8) []const u8;

    pub fn handleKey(self: *TokenStreamView, key: Key) bool;

    pub fn handleMouse(self: *TokenStreamView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TokenStreamView, area: Rect, buf: *Buffer) void;
};

pub const StreamToken = struct {
    id: u32,
    piece: []const u8,
    latency_ms: f64 = 0,
    special: bool = false,
};
```
