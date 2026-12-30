# SankeyDiagram

`SankeyDiagram`: how much flows from the things on the left to those on
the right, in bands as thick as the amount.

![SankeyDiagram](../screenshots/sankey_diagram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSankeyDiagram(s: *Stage) !void {
    try s.widget(zui.charts.SankeyDiagram{
        .sources = &.{ "walk in", "booked", "online" },
        .targets = &.{ "ramen", "rice", "tea" },
        .links = &.{
            .{ .from = 0, .to = 0, .value = 30 },
            .{ .from = 0, .to = 2, .value = 14 },
            .{ .from = 1, .to = 0, .value = 18 },
            .{ .from = 1, .to = 1, .value = 16 },
            .{ .from = 2, .to = 1, .value = 22 },
            .{ .from = 2, .to = 2, .value = 6 },
        },
    });
}
```

## Reference

From [`src/widget/sankey_diagram.zig`](../../src/widget/sankey_diagram.zig).

```zig
pub const SankeyDiagram = struct {
    sources: []const []const u8 = &.{},
    targets: []const []const u8 = &.{},
    /// The first 64 are drawn.
    links: []const SankeyLink = &.{},
    /// One for each source, starting over when there are more.
    colors: []const Color = &.{ .blue, .green, .yellow, .magenta, .cyan, .red },
    style: Style = .{},
    label_style: Style = .{},

    pub fn render(self: SankeyDiagram, area: Rect, buf: *Buffer) void;
};

pub const SankeyLink = struct {
    /// Indices of `sources` and `targets`.
    from: usize = 0,
    to: usize = 0,
    value: f64 = 0,
};
```
