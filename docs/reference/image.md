# Image

`Image`: a picture from half blocks, two pixels to a cell.

The pixels come from you. There is no decoder for image files.

![Image](../screenshots/image.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawImage(s: *Stage) !void {
    const picture = try s.once(@as([64 * 36]zui.Color.Rgb, undefined));
    for (picture, 0..) |*p, i| {
        const x: f64 = @floatFromInt(i % 64);
        const y: f64 = @floatFromInt(i / 64);
        const hill = 25 - 5 * @sin(x / 9) - 2 * @sin(x / 3.7);
        const sun = std.math.hypot(x - 45, y - 12);
        p.* = if (y > hill) .{ .r = 20, .g = @intFromFloat(70 + (y - hill) * 5), .b = 60 } else if (sun < 7) .{ .r = 255, .g = 225, .b = 130 } else .{ .r = @intFromFloat(70 + y * 5), .g = @intFromFloat(60 + y * 3), .b = @intFromFloat(140 - y * 2) };
    }
    try s.widget(zui.Image{ .pixels = picture, .width = 64, .height = 36 });
}
```

## Reference

From [`src/widget/image.zig`](../../src/widget/image.zig).

```zig
pub const Image = struct {
    /// Row by row, `width * height` of them.
    pixels: []const Color.Rgb,
    width: u32,
    height: u32,
    /// `contain` keeps the shape and leaves the rest of the area alone.
    fit: enum { contain, stretch } = .contain,

    /// The part of the area that is drawn on.
    pub fn imageArea(self: Image, area: Rect) Rect;

    pub fn render(self: Image, area: Rect, buf: *Buffer) void;
};
```
