# BranchHotspots

`BranchHotspots`: disassembly annotated with branch misprediction rates,
loop trip counts, and sampled cycle shares.

![BranchHotspots](../screenshots/branch_hotspots.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBranchHotspots(s: *Stage) !void {
    try s.widget(zui.dev.BranchHotspots{
        .symbol_name = "whiskSimd+branches",
        .branches = &.{
            .{ .pc_addr = 0x1028, .mnemonic = "jb .clamp_brix", .mispredict_tenths_pct = 164, .trip_count = 4096, .cycle_share_pct = 38 },
            .{ .pc_addr = 0x1044, .mnemonic = "je .skip_glaze", .mispredict_tenths_pct = 52, .trip_count = 2048, .cycle_share_pct = 19 },
            .{ .pc_addr = 0x1060, .mnemonic = "jg .vent_steam", .mispredict_tenths_pct = 118, .trip_count = 1024, .cycle_share_pct = 27 },
            .{ .pc_addr = 0x107c, .mnemonic = "jne .lane_tail", .mispredict_tenths_pct = 7, .trip_count = 32768, .cycle_share_pct = 9 },
        },
    });
}
```

## Reference

From [`src/widget/branch_hotspots.zig`](../../src/widget/branch_hotspots.zig).

```zig
pub const BranchHotspots = struct {
    symbol_name: []const u8 = "hotLoop",
    branches: []const BranchInstructionRow = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_trips: bool = true,
    show_cycles: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No branch samples recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    addr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn peakMispredictTenths(self: BranchHotspots) u16;

    pub fn takeJump(self: *BranchHotspots) ?usize;

    pub fn handleKey(self: *BranchHotspots, key: Key) bool;

    pub fn handleMouse(self: *BranchHotspots, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BranchHotspots, area: Rect, buf: *Buffer) void;
};

pub const BranchInstructionRow = struct {
    pc_addr: u64,
    mnemonic: []const u8,
    mispredict_tenths_pct: u16 = 0,
    trip_count: u32 = 0,
    cycle_share_pct: u8 = 0,
};
```
