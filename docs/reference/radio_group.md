# RadioGroup

`Checkbox` and `RadioGroup`: simple boolean and single-choice inputs.

![RadioGroup](../screenshots/radio_group.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRadioGroup(s: *Stage) !void {
    try s.widget(zui.RadioGroup{
        .options = &.{ "small", "regular", "large" },
        .selected = 1,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/toggle.zig`](../../src/widget/toggle.zig).

```zig
pub const RadioGroup = struct {
    options: []const []const u8,
    selected: usize = 0,
    /// Options that cannot be chosen, one flag per option.
    disabled: []const bool = &.{},
    style: Style = .{},
    selected_style: Style = .{},
    disabled_style: Style = Style.default.withDim(),
    /// Highlights the whole selected row; useful when the group has focus.
    focused: bool = false,
    focused_style: Style = Style.default.withReverse(),
    selected_symbol: []const u8 = "(•) ",
    unselected_symbol: []const u8 = "( ) ",
    direction: enum { vertical, horizontal } = .vertical,
    /// Cells between options when horizontal.
    spacing: u16 = 2,

    pub fn selectNext(self: *RadioGroup) void;

    pub fn selectPrevious(self: *RadioGroup) void;

    /// Arrows move the selection while focused. A vertical group uses
    /// Up/Down and a horizontal one Left/Right, so the keys match what
    /// the user sees. Returns whether the key was consumed.
    pub fn handleKey(self: *RadioGroup, key: Key) bool;

    /// A left press chooses the option under it. Returns whether the event
    /// was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *RadioGroup, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RadioGroup, area: Rect, buf: *Buffer) void;
};
```
