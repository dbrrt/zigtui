# HotKeyTracker

`HotKeyTracker`: top-K accessed KV keys and prefixes ranked by ops/s,
bandwidth share `%`, hash slot ID, and single-slot concentration warning.

![HotKeyTracker](../screenshots/hot_key_tracker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHotKeyTracker(s: *Stage) !void {
    try s.widget(zui.db.HotKeyTracker{
        .title = "Hot Keys: redis-bistro",
        .keys = &.{
            .{ .key_pattern = "menu:daily_special:paris", .hash_slot = 9412, .ops_per_sec = 48_200, .traffic_share_pct = 41, .pinned_hot = true },
            .{ .key_pattern = "stock:saffron:grams", .hash_slot = 3104, .ops_per_sec = 19_400, .traffic_share_pct = 17 },
            .{ .key_pattern = "table:status:terrace", .hash_slot = 1820, .ops_per_sec = 6_800, .traffic_share_pct = 6 },
        },
    });
}
```

## Reference

From [`src/widget/hot_key_tracker.zig`](../../src/widget/hot_key_tracker.zig).

```zig
pub const HotKeyTracker = struct {
    title: []const u8 = "Hot-Key Tracker",
    warn_share_pct: u8 = 25,
    keys: []const HotKeyRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_slots: bool = true,
    show_bandwidth_share: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hot keys detected above threshold",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    slot_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hotConcentrationCount(self: HotKeyTracker) usize;

    pub fn takeInspect(self: *HotKeyTracker) ?usize;

    pub fn handleKey(self: *HotKeyTracker, key: Key) bool;

    pub fn handleMouse(self: *HotKeyTracker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HotKeyTracker, area: Rect, buf: *Buffer) void;
};

pub const HotKeyRow = struct {
    key_pattern: []const u8,
    hash_slot: u16 = 4096,
    ops_per_sec: u32 = 8_500,
    traffic_share_pct: u8 = 18,
    pinned_hot: bool = false,
};
```
