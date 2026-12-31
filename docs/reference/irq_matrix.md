# IrqMatrix

`IrqMatrix`: hardware interrupts-by-CPU-core rate grid (`/proc/interrupts`)
highlighting skewed SMP affinity masks, total IRQ/s, and controller chip.

![IrqMatrix](../screenshots/irq_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIrqMatrix(s: *Stage) !void {
    try s.widget(zui.sys.IrqMatrix{
        .title = "IRQ Affinity (CPU0..3)",
        .lines = &.{
            .{ .irq_id = "129", .device_name = "nvme0q1", .chip_type = "MSI-X", .core_rates = .{ 840, 810, 795, 825 }, .skewed_affinity = false },
            .{ .irq_id = "144", .device_name = "eth0-rx0", .chip_type = "MSI-X", .core_rates = .{ 9600, 12, 0, 0 }, .skewed_affinity = true },
            .{ .irq_id = "152", .device_name = "xhci-pos", .chip_type = "MSI", .core_rates = .{ 110, 105, 98, 102 }, .skewed_affinity = false },
        },
    });
}
```

## Reference

From [`src/widget/irq_matrix.zig`](../../src/widget/irq_matrix.zig).

```zig
pub const IrqMatrix = struct {
    title: []const u8 = "IRQ Affinity Matrix (CPU0..3)",
    lines: []const IrqLineRow = &.{},
    selected: usize = 0,
    rebalance_requested: ?usize = null,
    show_chip: bool = true,
    show_core_grid: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hardware IRQ lines sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    balanced_success_style: Style = Style.default.withFg(.green),
    skewed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    irq_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn skewedCount(self: IrqMatrix) usize;

    pub fn rowTotalRate(ln: IrqLineRow) u64;

    pub fn takeRebalance(self: *IrqMatrix) ?usize;

    pub fn handleKey(self: *IrqMatrix, key: Key) bool;

    pub fn handleMouse(self: *IrqMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IrqMatrix, area: Rect, buf: *Buffer) void;
};

pub const IrqLineRow = struct {
    irq_id: []const u8,
    device_name: []const u8,
    chip_type: []const u8 = "PCI-MSI",
    core_rates: [4]u32 = .{ 0, 0, 0, 0 },
    skewed_affinity: bool = false,
};
```
