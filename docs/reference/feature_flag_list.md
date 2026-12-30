# FeatureFlagList

`FeatureFlagList`: flags that are on for some of the users, with a bar to
set for how many.

![FeatureFlagList](../screenshots/feature_flag_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFeatureFlagList(s: *Stage) !void {
    const flags = try s.once([_]zui.ops.FeatureFlag{
        .{ .name = "order-at-table", .enabled = true, .percent = 100 },
        .{ .name = "split-the-bill", .enabled = true, .percent = 25, .note = "until June" },
        .{ .name = "wine-pairing", .enabled = true, .percent = 5 },
        .{ .name = "robot-waiter", .percent = 50, .note = "paused" },
    });
    try s.widget(zui.ops.FeatureFlagList{ .flags = flags, .selected = 1 });
}
```

## Reference

From [`src/widget/feature_flag_list.zig`](../../src/widget/feature_flag_list.zig).

```zig
pub const FeatureFlagList = struct {
    /// Changed in place.
    flags: []FeatureFlag = &.{},
    selected: usize = 0,
    offset: usize = 0,
    changed: ?usize = null,
    /// Percent to go up or down by with one key.
    step: u8 = 5,
    bar_width: u16 = 12,
    focused: bool = true,
    style: Style = .{},
    on_style: Style = Style.default.withFg(.green),
    off_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The flag that was changed, once.
    pub fn takeChanged(self: *FeatureFlagList) ?usize;

    /// Space turns a flag on or off, and Left and Right change for how many.
    pub fn handleKey(self: *FeatureFlagList, key: Key, area: Rect) bool;

    /// A click on the sign turns a flag on or off, and one on the bar sets
    /// for how many.
    pub fn handleMouse(self: *FeatureFlagList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FeatureFlagList, area: Rect, buf: *Buffer) void;
};

pub const FeatureFlag = struct {
    name: []const u8,
    enabled: bool = false,
    /// Who sees it while it is on.
    percent: u8 = 100,
    note: []const u8 = "",
};
```
