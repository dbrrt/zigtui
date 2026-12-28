# KeyValues

`KeyValues`: labels and their values, one pair per row, with the values
aligned.

![KeyValues](../screenshots/key_values.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKeyValues(s: *Stage) !void {
    try s.widget(zui.KeyValues{
        .entries = &.{
            .{ .label = "Context", .value = "staging" },
            .{ .label = "User", .value = "admin" },
            .{ .label = "Orders", .value = "31" },
        },
        .label_style = Style.default.withFg(.yellow),
    });
}
```

## Reference

From [`src/widget/key_values.zig`](../../src/widget/key_values.zig).

```zig
pub const KeyValues = struct {
    entries: []const KeyValue,
    label_style: Style = Style.default.withBold(),
    value_style: Style = .{},
    /// Written straight after each label.
    separator: []const u8 = ":",
    /// Continue long values on further rows instead of cutting them.
    wrap: bool = false,

    /// Columns needed to show every pair in full.
    pub fn width(self: KeyValues) u16;

    /// Rows needed at this width.
    pub fn height(self: KeyValues, max_width: u16) u16;

    pub fn render(self: KeyValues, area: Rect, buf: *Buffer) void;
};

pub const KeyValue = struct {
    label: []const u8,
    value: []const u8,
};
```
