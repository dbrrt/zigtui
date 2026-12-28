# StatusBar

`StatusBar`: one row with segments at the left, center and right. The
least important ones go first when space runs out.

![StatusBar](../screenshots/status_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStatusBar(s: *Stage) !void {
    try s.widget(zui.StatusBar{
        .left = &.{ .{ .content = .{ .text = "OPEN" }, .style = Style.default.withBold() }, .{ .content = .{ .text = "table 7" } } },
        .center = &.{.{ .content = .{ .text = "3 orders" } }},
        .right = &.{.{ .content = .{ .text = "19:04" } }},
    });
}
```

## Reference

From [`src/widget/status_bar.zig`](../../src/widget/status_bar.zig).

```zig
pub const StatusBar = struct {
    left: []const StatusSegment = &.{},
    center: []const StatusSegment = &.{},
    right: []const StatusSegment = &.{},
    style: Style = Style.default.withReverse(),
    /// Blank cells on both sides of each segment.
    padding: u16 = 1,
    separator: []const u8 = "",

    /// Segments past this many in a group are not drawn.
    pub const max_segments = 32;

    pub fn render(self: StatusBar, area: Rect, buf: *Buffer) void;
};

pub const StatusSegment = struct {
    content: Content,
    style: Style = .{},
    /// The lowest is dropped first. Of equal ones, the last.
    priority: u8 = 100,
};
```
