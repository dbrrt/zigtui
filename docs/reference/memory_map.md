# MemoryMap

`MemoryMap`: what a range of memory is used for, as one long bar broken
into rows, with the regions named below.

![MemoryMap](../screenshots/memory_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMemoryMap(s: *Stage) !void {
    try s.widget(zui.dev.MemoryMap{
        .selected = 2,
        .start = 0x2000_0000,
        .size = 256 * 1024,
        .regions = &.{
            .{ .name = "vectors", .start = 0x2000_0000, .size = 4 * 1024, .color = .red },
            .{ .name = "data", .start = 0x2000_1000, .size = 36 * 1024, .color = .blue },
            .{ .name = "orders", .start = 0x2000_a000, .size = 96 * 1024, .color = .green },
            .{ .name = "heap", .start = 0x2002_8000, .size = 48 * 1024, .color = .magenta },
            .{ .name = "stack", .start = 0x2003_c000, .size = 16 * 1024, .color = .cyan },
        },
    });
}
```

## Reference

From [`src/widget/memory_map.zig`](../../src/widget/memory_map.zig).

```zig
pub const MemoryMap = struct {
    /// In order, and not overlapping. What is between them is free.
    regions: []const MemoryRegion = &.{},
    start: u64 = 0,
    size: u64 = 0,
    selected: usize = 0,
    /// Rows of the bar. The names take the rest.
    bar_height: u16 = 2,
    focused: bool = true,
    style: Style = .{},
    free_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Up, Down, Left and Right go from region to region.
    pub fn handleKey(self: *MemoryMap, key: Key) bool;

    /// A click selects a region, in the bar or by its name.
    pub fn handleMouse(self: *MemoryMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MemoryMap, area: Rect, buf: *Buffer) void;
};

pub const MemoryRegion = struct {
    name: []const u8,
    start: u64,
    size: u64,
    color: style_mod.Color = .default,
};
```
