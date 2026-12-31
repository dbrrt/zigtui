# FreezeBanner

`FreezeBanner`: deploy-window lock strip displaying active change-freeze
policy, exception approvers, and emergency break-glass override key.

![FreezeBanner](../screenshots/freeze_banner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFreezeBanner(s: *Stage) !void {
    try s.widget(zui.ops.FreezeBanner{
        .policy_name = "Dinner-Rush Freeze",
        .window_label = "Fri 18-23 UTC",
        .reason = "Peak Friday table-ordering SLA lock",
        .approvers = &.{ "@chef-ops", "@sre-lead", "@vp-eng" },
    });
}
```

## Reference

From [`src/widget/freeze_banner.zig`](../../src/widget/freeze_banner.zig).

```zig
pub const FreezeBanner = struct {
    policy_name: []const u8 = "Dinner-Rush Deploy Freeze",
    window_label: []const u8 = "Fri 18:00-23:00 UTC",
    reason: []const u8 = "Peak table-ordering SLA guard",
    approvers: []const []const u8 = &.{ "@sre-lead", "@vp-eng" },
    locked: bool = true,
    override_requested: bool = false,
    show_window: bool = true,
    show_reason: bool = true,
    show_approvers: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    open_success_style: Style = Style.default.withFg(.green).withBold(),
    freeze_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    override_danger_style: Style = Style.default.withFg(.red).withBold(),
    approver_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeOverride(self: *FreezeBanner) bool;

    pub fn handleKey(self: *FreezeBanner, key: Key) bool;

    pub fn handleMouse(self: *FreezeBanner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FreezeBanner, area: Rect, buf: *Buffer) void;
};
```
