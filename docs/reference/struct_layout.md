# StructLayout

`StructLayout`: memory layout of a struct's fields with byte offsets, sizes,
alignment padding holes, and share bars.

![StructLayout](../screenshots/struct_layout.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStructLayout(s: *Stage) !void {
    try s.widget(zui.dev.StructLayout{
        .type_name = "OrderHeader",
        .align_bytes = 8,
        .selected = 0,
        .fields = &.{
            .{ .name = "ticket_id", .type_name = "u64", .offset_bytes = 0, .size_bytes = 8 },
            .{ .name = "station", .type_name = "u8", .offset_bytes = 8, .size_bytes = 1 },
            .{ .name = "pad", .offset_bytes = 9, .size_bytes = 3, .is_padding = true },
            .{ .name = "covers", .type_name = "u32", .offset_bytes = 12, .size_bytes = 4 },
            .{ .name = "opened_ms", .type_name = "i64", .offset_bytes = 16, .size_bytes = 8 },
        },
    });
}
```

## Reference

From [`src/widget/struct_layout.zig`](../../src/widget/struct_layout.zig).

```zig
pub const StructLayout = struct {
    type_name: []const u8 = "",
    align_bytes: u16 = 8,
    fields: []const StructField = &.{},
    show_header: bool = true,
    show_bars: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "Empty struct",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    pad_warning_style: Style = Style.default.withFg(.yellow),
    offset_style: Style = Style.default.withDim(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Field index chosen with Enter or double-click, once.
    pub fn takePicked(self: *StructLayout) ?usize;

    /// Total byte span covered by `fields`.
    pub fn totalBytes(self: StructLayout) u64;

    /// Total alignment padding bytes across `fields`.
    pub fn paddingBytes(self: StructLayout) u64;

    pub fn handleKey(self: *StructLayout, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *StructLayout, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StructLayout, area: Rect, buf: *Buffer) void;
};

pub const StructField = struct {
    name: []const u8,
    type_name: []const u8 = "",
    offset_bytes: u32 = 0,
    size_bytes: u32 = 0,
    is_padding: bool = false,
};
```
