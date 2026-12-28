# StatTile

`StatTile`: one number with its name, its change, and its history.

![StatTile](../screenshots/stat_tile.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStatTile(s: *Stage) !void {
    const history = [_]f64{ 3, 5, 4, 6, 8, 7, 9, 12, 11, 14, 13, 16, 15, 18 };
    _ = try s.on(s.at(0, 0, 19, 6), zui.StatTile{ .label = "Orders today", .value = "142", .change = 12.5, .history = &history, .big = true });
    _ = try s.on(s.at(21, 0, 21, 6), zui.StatTile{ .label = "Waiting time", .value = "9:30", .change = 4.2, .rising_is = .bad, .history = &history, .big = true });
}
```

## Reference

From [`src/widget/stat_tile.zig`](../../src/widget/stat_tile.zig).

```zig
pub const StatTile = struct {
    label: []const u8,
    /// Already written out, see `format.compact`.
    value: []const u8,
    /// In percent.
    change: ?f64 = null,
    /// Whether a rise is good news, bad news, or neither.
    rising_is: enum { good, bad, neutral } = .good,
    /// Earlier values, drawn at the bottom when there is room.
    history: []const f64 = &.{},
    /// Write the value in large letters, where they fit.
    big: bool = false,
    style: Style = Style.default.withBold(),
    label_style: Style = Style.default.withDim(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),
    bar_style: Style = Style.default.withFg(.blue),

    pub fn render(self: StatTile, area: Rect, buf: *Buffer) void;
};
```
