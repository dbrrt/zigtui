# Skeleton

`Skeleton`: gray shapes in place of content that is still loading.

![Skeleton](../screenshots/skeleton.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSkeleton(s: *Stage) !void {
    try s.widget(zui.Skeleton{ .shape = .list, .step = 14 });
}
```

## Reference

From [`src/widget/skeleton.zig`](../../src/widget/skeleton.zig).

```zig
pub const Skeleton = struct {
    shape: enum {
        /// Lines of uneven length.
        text,
        /// A sign and a line per item.
        list,
        /// All of the area.
        block,
    } = .text,
    /// Count this up on every tick to have a gleam pass over it.
    step: ?usize = null,
    symbol: []const u8 = "▒",
    style: Style = Style.default.withDim(),
    accent_style: Style = .{},

    pub fn render(self: Skeleton, area: Rect, buf: *Buffer) void;
};
```
