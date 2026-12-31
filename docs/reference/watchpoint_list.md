# WatchpointList

`WatchpointList`: hardware data-breakpoint table (`read`, `write`, `rw`)
showing watched address range, byte mask, and hit count.

![WatchpointList](../screenshots/watchpoint_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWatchpointList(s: *Stage) !void {
    try s.widget(zui.dev.WatchpointList{
        .title = "Hardware Watchpoints",
        .max_hw_slots = 4,
        .watchpoints = &.{
            .{ .hw_slot = 0, .address = 0x1004a20, .byte_len = 8, .byte_mask = 0xff, .access = .write, .symbol = "sauce.temp_c", .hits = 14 },
            .{ .hw_slot = 1, .address = 0x1004a28, .byte_len = 4, .byte_mask = 0x0f, .access = .read_write, .symbol = "sauce.ph", .hits = 3 },
            .{ .hw_slot = 2, .address = 0x1008c00, .byte_len = 8, .byte_mask = 0xff, .access = .read, .symbol = "oven.steam_kpa", .hits = 9 },
            .{ .hw_slot = 3, .address = 0x1009110, .byte_len = 2, .byte_mask = 0x03, .access = .write, .symbol = "timer.skew", .hits = 0, .enabled = false },
        },
    });
}
```

## Reference

From [`src/widget/watchpoint_list.zig`](../../src/widget/watchpoint_list.zig).

```zig
pub const WatchpointList = struct {
    title: []const u8 = "Hardware Watchpoints",
    max_hw_slots: u8 = 4,
    watchpoints: []const WatchpointEntry = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_masks: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hardware watchpoints set",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    write_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rw_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    addr_info_style: Style = Style.default.withFg(.cyan),
    disabled_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn accessBadge(a: WatchAccessMode) []const u8;

    pub fn enabledCount(self: WatchpointList) usize;

    pub fn takeToggle(self: *WatchpointList) ?usize;

    pub fn handleKey(self: *WatchpointList, key: Key) bool;

    pub fn handleMouse(self: *WatchpointList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WatchpointList, area: Rect, buf: *Buffer) void;
};

pub const WatchAccessMode = enum {
    write,
    read,
    read_write,
};

pub const WatchpointEntry = struct {
    hw_slot: u8 = 0,
    address: u64,
    byte_len: u8 = 8,
    byte_mask: u8 = 0xff,
    access: WatchAccessMode = .write,
    symbol: []const u8 = "",
    hits: u32 = 0,
    enabled: bool = true,
};
```
