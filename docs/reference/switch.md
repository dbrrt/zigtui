# Switch

`Switch`: an on/off control that reads as a state rather than a
checkbox. Use it for settings that take effect immediately.

![Switch](../screenshots/switch.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSwitch(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 22, 1), zui.Switch{ .on = true, .label = "Newsletter", .focused = true });
    _ = try s.on(s.at(0, 1, 22, 1), zui.Switch{ .on = false, .label = "SMS alerts" });
}
```

## Reference

From [`src/widget/switch.zig`](../../src/widget/switch.zig).

```zig
pub const Switch = struct {
    on: bool = false,
    label: []const u8 = "",
    focused: bool = false,
    disabled: bool = false,
    style: Style = .{},
    /// Applied to the indicator when on.
    on_style: Style = Style.default.withFg(.green),
    off_style: Style = Style.default.withDim(),
    disabled_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    on_symbol: []const u8 = "●",
    off_symbol: []const u8 = "○",
    on_text: []const u8 = "on",
    off_text: []const u8 = "off",

    pub fn toggle(self: *Switch) void;

    /// Space and Enter toggle; Left and Right set the state explicitly.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Switch, key: Key) bool;

    /// A left press on the switch or its label toggles. Returns whether the
    /// event was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Switch, event: MouseEvent, area: Rect) bool;

    pub fn width(self: Switch) u16;

    pub fn render(self: Switch, area: Rect, buf: *Buffer) void;
};
```
