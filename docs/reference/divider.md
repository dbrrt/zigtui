# Divider

`Divider`: a horizontal or vertical rule with an optional label.

![Divider](../screenshots/divider.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDivider(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 24, 1), zui.Divider{});
    _ = try s.on(s.at(0, 1, 24, 1), zui.Divider{ .label = .{ .text = "or" } });
    _ = try s.on(s.at(0, 2, 24, 1), zui.Divider{ .label = .{ .text = "today" }, .alignment = .left, .symbol = "┄" });
}
```

## Reference

From [`src/widget/divider.zig`](../../src/widget/divider.zig).

```zig
pub const Divider = struct {
    direction: geometry.Direction = .horizontal,
    /// Written on a horizontal rule.
    label: ?Content = null,
    alignment: rich.Alignment = .center,
    /// Defaults to a thin line in the direction.
    symbol: []const u8 = "",
    style: Style = Style.default.withDim(),
    label_style: Style = .{},

    pub fn render(self: Divider, area: Rect, buf: *Buffer) void;
};
```
