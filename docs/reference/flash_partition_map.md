# FlashPartitionMap

`FlashPartitionMap`: embedded SPI NOR / MTD flash partition layout
(`bootloader`, `slot_a`, `slot_b`, `nvs`) with erase wear and OTA boot flag.

![FlashPartitionMap](../screenshots/flash_partition_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFlashPartitionMap(s: *Stage) !void {
    try s.widget(zui.sys.FlashPartitionMap{
        .chip_title = "Espresso MCU Flash (8MiB)",
        .partitions = &.{
            .{ .part_name = "mcuboot", .role = .bootloader, .offset_hex = "0x0000", .size_kib = 64, .used_pct = 82, .erase_wear_cycles = 12 },
            .{ .part_name = "fw_slot_a", .role = .ota_slot_a, .offset_hex = "0x10000", .size_kib = 3584, .used_pct = 74, .erase_wear_cycles = 148, .ota_boot_active = true },
            .{ .part_name = "recipe_nvs", .role = .nvs_env, .offset_hex = "0x710000", .size_kib = 256, .used_pct = 66, .erase_wear_cycles = 5840 },
        },
    });
}
```

## Reference

From [`src/widget/flash_partition_map.zig`](../../src/widget/flash_partition_map.zig).

```zig
pub const FlashPartitionMap = struct {
    chip_title: []const u8 = "SPI NOR Flash Map (16MiB MTD)",
    partitions: []const FlashPartitionRow = &.{},
    selected: usize = 0,
    set_boot_slot_requested: ?usize = null,
    show_offsets: bool = true,
    show_wear: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No flash/MTD partitions defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_slot_success_style: Style = Style.default.withFg(.green).withBold(),
    high_wear_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    boot_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn roleTag(r: FlashPartRole) []const u8;

    pub fn activeSlotCount(self: FlashPartitionMap) usize;

    pub fn takeSetBootSlot(self: *FlashPartitionMap) ?usize;

    pub fn handleKey(self: *FlashPartitionMap, key: Key) bool;

    pub fn handleMouse(self: *FlashPartitionMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FlashPartitionMap, area: Rect, buf: *Buffer) void;
};

pub const FlashPartRole = enum {
    bootloader,
    ota_slot_a,
    ota_slot_b,
    nvs_env,
    filesystem,
};

pub const FlashPartitionRow = struct {
    part_name: []const u8,
    role: FlashPartRole = .ota_slot_a,
    offset_hex: []const u8 = "0x0000",
    size_kib: u32 = 1024,
    used_pct: u8 = 50,
    erase_wear_cycles: u32 = 0,
    ota_boot_active: bool = false,
};
```
