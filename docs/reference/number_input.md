# NumberInput

`NumberInput`: a number field with bounds, stepping and typing.

The value is a whole number. With `decimals` it counts the smallest
unit, so 1250 with two decimals reads 12.50 and never rounds.

![NumberInput](../screenshots/number_input.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawNumberInput(s: *Stage) !void {
    try s.widget(zui.NumberInput{ .value = 1250, .max = 9999, .decimals = 2, .prefix = "$", .focused = true });
}
```

## Reference

From [`src/widget/number_input.zig`](../../src/widget/number_input.zig).

```zig
pub const NumberInput = struct {
    value: i64 = 0,
    min: i64 = 0,
    max: i64 = 999,
    step: i64 = 1,
    focused: bool = false,
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    arrow_style: Style = Style.default.withDim(),
    /// Digits after the decimal point. Typed digits come in from the right,
    /// as on a cash register.
    decimals: u8 = 0,
    decimal_point: []const u8 = ".",
    /// Goes between groups of three digits, e.g. ",".
    separator: []const u8 = "",
    /// Rendered before the number, e.g. "$".
    prefix: []const u8 = "",
    /// Rendered after the number, e.g. " kg".
    suffix: []const u8 = "",
    /// Draw ▴▾ hints on the right.
    show_arrows: bool = true,

    /// Assigns a value, clamped into range.
    pub fn setValue(self: *NumberInput, value: i64) void;

    pub fn increment(self: *NumberInput) void;

    pub fn decrement(self: *NumberInput) void;

    /// Up/Right step up, Down/Left step down, Home/End jump to the
    /// bounds, digits type a value and Backspace removes a digit.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *NumberInput, key: Key) bool;

    /// The number as shown, with its prefix and suffix.
    pub fn format(self: NumberInput, w: *std.Io.Writer) std.Io.Writer.Error!void;

    /// The value as a fraction, 12.5 for 1250 with two decimals.
    pub fn toFloat(self: NumberInput) f64;

    /// A left press on an arrow steps, and so does the wheel. Returns
    /// whether the event was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *NumberInput, event: MouseEvent, area: Rect) bool;

    pub fn render(self: NumberInput, area: Rect, buf: *Buffer) void;
};
```
