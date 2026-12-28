# Checkbox

`Checkbox` and `RadioGroup`: simple boolean and single-choice inputs.

![Checkbox](../screenshots/checkbox.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCheckbox(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 20, 1), zui.Checkbox{ .label = "Show prices", .checked = true });
    _ = try s.on(s.at(0, 1, 20, 1), zui.Checkbox{ .label = "Vegetarian only", .focused = true });
    _ = try s.on(s.at(0, 2, 20, 1), zui.Checkbox{ .label = "Allergens", .mixed = true });
}
```

## Reference

From [`src/widget/toggle.zig`](../../src/widget/toggle.zig).

```zig
pub const Checkbox = struct {
    label: []const u8 = "",
    checked: bool = false,
    /// Neither on nor off, for a box that stands for several others.
    /// Toggling it checks it.
    mixed: bool = false,
    disabled: bool = false,
    /// Draws the focus marker; drive this from your own focus handling.
    focused: bool = false,
    style: Style = .{},
    checked_style: Style = .{},
    disabled_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    checked_symbol: []const u8 = "[x] ",
    mixed_symbol: []const u8 = "[-] ",
    unchecked_symbol: []const u8 = "[ ] ",

    pub fn toggle(self: *Checkbox) void;

    /// Space and Enter toggle a focused checkbox. Returns whether the
    /// key was consumed, matching the other input widgets.
    pub fn handleKey(self: *Checkbox, key: Key) bool;

    /// A left press on the box or its label toggles. Returns whether the
    /// event was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Checkbox, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Checkbox, area: Rect, buf: *Buffer) void;

    /// Width needed to render the checkbox and its label.
    pub fn width(self: Checkbox) u16;
};
```
