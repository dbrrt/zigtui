# ReviewThread

`ReviewThread`: the comments on a line of code, folded to one row once it
is resolved.

![ReviewThread](../screenshots/review_thread.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReviewThread(s: *Stage) !void {
    try s.widget(zui.git.ReviewThread{
        .place = "src/orders.zig:31",
        .code = "try carry(order.soup, order.table);",
        .comments = &.{
            .{ .author = "Grace", .age = "3h", .text = "The table can be null for takeaway orders. Should they not go to the counter?" },
            .{ .author = "Linus", .age = "2h", .text = "They never get here, `serve` returns early." },
            .{ .author = "Grace", .age = "1h", .text = "Then an assert would help the next reader." },
        },
    });
}
```

## Reference

From [`src/widget/review_thread.zig`](../../src/widget/review_thread.zig).

```zig
pub const ReviewThread = struct {
    /// Such as `src/orders.zig:31`.
    place: []const u8 = "",
    /// The code it is about.
    code: []const u8 = "",
    comments: []const ReviewComment = &.{},
    resolved: bool = false,
    is_open: bool = true,
    /// First row of the comments on screen.
    scroll: usize = 0,
    changed: bool = false,
    reply: bool = false,
    focused: bool = true,
    style: Style = .{},
    place_style: Style = Style.default.withFg(.cyan),
    author_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    resolved_style: Style = Style.default.withFg(.green),
    selected_style: Style = Style.default.withReverse(),

    /// Whether `resolved` was changed, once.
    pub fn takeChanged(self: *ReviewThread) bool;

    /// Whether to open an input for an answer, once.
    pub fn takeReply(self: *ReviewThread) bool;

    /// Rows for all of it.
    pub fn height(self: ReviewThread, width: u16) usize;

    /// Enter folds, `x` resolves or opens it again, and `r` asks for a reply.
    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *ReviewThread, key: Key, area: Rect) bool;

    /// A click on the first row folds, and the wheel scrolls.
    pub fn handleMouse(self: *ReviewThread, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReviewThread, area: Rect, buf: *Buffer) void;
};

pub const ReviewComment = struct {
    author: []const u8,
    /// Such as `2h`.
    age: []const u8 = "",
    text: []const u8,
};
```
