# BigText

`BigText`: large letters made of blocks, for clocks, titles and numbers.

The font has the letters, digits and common marks of ASCII. Small letters
look like capitals, and other characters are left blank.

![BigText](../screenshots/big_text.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBigText(s: *Stage) !void {
    try s.widget(zui.BigText{ .content = "19:04", .style = Style.default.withFg(.cyan), .alignment = .center });
}
```

## Reference

From [`src/widget/big_text.zig`](../../src/widget/big_text.zig).

```zig
pub const BigText = struct {
    content: []const u8,
    /// `half` puts two dots in a cell, and letters are 3 rows high. `full`
    /// uses two cells for a dot, for 5 rows.
    size: enum { half, full } = .half,
    alignment: rich.Alignment = .left,
    style: Style = .{},

    pub fn width(self: BigText) u16;

    pub fn height(self: BigText) u16;

    pub fn render(self: BigText, area: Rect, buf: *Buffer) void;
};
```
