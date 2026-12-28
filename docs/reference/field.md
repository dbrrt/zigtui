# Field

`Field`: the label, help text and validation error around an input.

The field never touches the input itself — it draws the chrome and
hands back the rectangle the input should render into:

```zig
const field = zui.Field{ .label = "Email", .error_message = self.email_error };
field.render(area, buf);
self.email.render(field.inputArea(area), buf);
```

![Field](../screenshots/field.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawField(s: *Stage) !void {
    const field = try s.keep(zui.Field{
        .label = "Name",
        .required = true,
        .label_width = 9,
        .error_message = "Required",
        .count = 0,
        .max_count = 40,
    });
    try s.show(field, s.area);
    const input = try s.once(zui.TextInput.init(s.arena));
    if (s.first) {
        input.placeholder = "your name";
        input.focused = true;
    }
    try s.show(input, field.inputArea(s.area));
}
```

## Reference

From [`src/widget/field.zig`](../../src/widget/field.zig).

```zig
pub const Field = struct {
    label: []const u8 = "",
    /// Hint shown under the input while there is no error.
    help: []const u8 = "",
    /// When set, the field reads as invalid and this replaces the help.
    error_message: ?[]const u8 = null,
    /// Shown instead of the help while there is no error. The field still
    /// counts as valid.
    warning_message: ?[]const u8 = null,
    warning_style: Style = Style.default.withFg(.yellow),
    /// Characters typed so far, shown at the right under the input.
    count: ?usize = null,
    /// The most there may be. Going over it turns the count red.
    max_count: ?usize = null,
    /// Marks the label with `required_marker`.
    required: bool = false,
    label_style: Style = .{},
    help_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),
    required_style: Style = Style.default.withFg(.red),
    required_marker: []const u8 = " *",
    /// Put the label in a fixed-width gutter to the left of the input
    /// instead of on its own line above it.
    label_width: ?u16 = null,
    /// Rows the input itself occupies.
    input_height: u16 = 1,

    pub fn isValid(self: Field) bool;

    /// Total rows this field needs, including its input.
    pub fn height(self: Field) u16;

    /// Where the input should render.
    pub fn inputArea(self: Field, area: Rect) Rect;

    pub fn render(self: Field, area: Rect, buf: *Buffer) void;
};
```
