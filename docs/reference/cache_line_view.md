# CacheLineView

`CacheLineView`: struct and array cache-line occupancy map flagging
false-sharing hot fields and splits across `64B` cache-line boundaries.

![CacheLineView](../screenshots/cache_line_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCacheLineView(s: *Stage) !void {
    try s.widget(zui.dev.CacheLineView{
        .struct_name = "struct OvenOrderRing",
        .line_bytes = 64,
        .fields = &.{
            .{ .field_name = "brix_lut_ptr", .offset_b = 0, .size_b = 16, .writer_thread = "init", .sharing = .read_mostly },
            .{ .field_name = "head_ticket", .offset_b = 16, .size_b = 8, .writer_thread = "expo-0", .sharing = .false_sharing },
            .{ .field_name = "tail_ticket", .offset_b = 24, .size_b = 8, .writer_thread = "oven-1", .sharing = .false_sharing },
            .{ .field_name = "crumb_span", .offset_b = 56, .size_b = 16, .writer_thread = "prep-2", .sharing = .cold },
        },
    });
}
```

## Reference

From [`src/widget/cache_line_view.zig`](../../src/widget/cache_line_view.zig).

```zig
pub const CacheLineView = struct {
    struct_name: []const u8 = "CacheLineMap",
    line_bytes: u16 = 64,
    fields: []const CacheFieldSlot = &.{},
    selected: usize = 0,
    align_requested: ?usize = null,
    show_map_strip: bool = true,
    show_threads: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No struct fields mapped",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cold_info_style: Style = Style.default.withFg(.cyan),
    read_success_style: Style = Style.default.withFg(.green),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    pad_muted_style: Style = Style.default.withDim(),
    boundary_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn crossesBoundary(f: CacheFieldSlot, line_bytes: u16) bool;

    pub fn hazardCount(self: CacheLineView) usize;

    pub fn takeAlign(self: *CacheLineView) ?usize;

    pub fn handleKey(self: *CacheLineView, key: Key) bool;

    pub fn handleMouse(self: *CacheLineView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CacheLineView, area: Rect, buf: *Buffer) void;
};

pub const CacheFieldSharing = enum {
    cold,
    read_mostly,
    false_sharing,
    padding,
};

pub const CacheFieldSlot = struct {
    field_name: []const u8,
    offset_b: u16,
    size_b: u16,
    writer_thread: []const u8 = "",
    sharing: CacheFieldSharing = .cold,
};
```
