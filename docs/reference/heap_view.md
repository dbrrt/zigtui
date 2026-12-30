# HeapView

`HeapView`: live heap allocation types with byte footprint, object count,
growth delta, and keys to inspect a site or request garbage collection.

![HeapView](../screenshots/heap_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHeapView(s: *Stage) !void {
    try s.widget(zui.dev.HeapView{
        .selected = 0,
        .sites = &.{
            .{ .type_name = "OrderTicket", .live_bytes = 12_582_912, .live_count = 4_800, .delta_bytes = 1_572_864 },
            .{ .type_name = "DishPhoto", .live_bytes = 8_388_608, .live_count = 64, .delta_bytes = -524_288 },
            .{ .type_name = "TableSession", .live_bytes = 3_145_728, .live_count = 320, .delta_bytes = 262_144 },
            .{ .type_name = "PriceCache", .live_bytes = 1_048_576, .live_count = 16 },
        },
    });
}
```

## Reference

From [`src/widget/heap_view.zig`](../../src/widget/heap_view.zig).

```zig
pub const HeapView = struct {
    sites: []const HeapSite = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No live allocations",
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.cyan),
    growth_style: Style = Style.default.withFg(.yellow),
    shrink_style: Style = Style.default.withFg(.green),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, collect_garbage };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *HeapView) ?Request;

    /// Saturating sum of live bytes across all sites.
    pub fn totalBytes(self: HeapView) u64;

    /// Enter inspects an allocation site, and `g` requests garbage collection
    /// or a fresh heap snapshot.
    pub fn handleKey(self: *HeapView, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *HeapView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HeapView, area: Rect, buf: *Buffer) void;
};

pub const HeapSite = struct {
    type_name: []const u8,
    live_bytes: u64 = 0,
    live_count: u64 = 0,
    delta_bytes: i64 = 0,
};
```
