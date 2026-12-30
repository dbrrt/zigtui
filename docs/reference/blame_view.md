# BlameView

`BlameView`: code with the commit that last changed each line. The newer
a commit is, the brighter it is shown.

![BlameView](../screenshots/blame_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBlameView(s: *Stage) !void {
    try s.widget(zui.code.BlameView{
        .language = zui.syntax.Language.named("zig"),
        .selected = 2,
        .lines = &.{ 0, 1, 1, 2, 0, 0 },
        .commits = &.{
            .{ .id = "3f9a1c0", .author = "Grace", .age = "2y", .days = 730, .summary = "Serve orders" },
            .{ .id = "b27e4d8", .author = "Ada", .age = "3d", .days = 3, .summary = "Hold soup until the table is set" },
            .{ .id = "91c05be", .author = "Linus", .age = "5w", .days = 35, .summary = "Report errors while carrying" },
        },
        .content =
        \\fn serve(order: Order) !void {
        \\    if (!order.isSet())
        \\        return error.TableNotSet;
        \\    try carry(order.soup);
        \\    order.done = true;
        \\}
        ,
    });
}
```

## Reference

From [`src/widget/blame_view.zig`](../../src/widget/blame_view.zig).

```zig
pub const BlameView = struct {
    content: []const u8 = "",
    commits: []const BlameCommit = &.{},
    /// For each line, the index of its commit.
    lines: []const u32 = &.{},
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?u32 = null,
    /// Columns for the commit. Without room for as many columns of code, or
    /// with fewer than 4, it is left out.
    commit_width: u16 = 22,
    /// Up to how many days old a commit is new, and then recent.
    new_days: u32 = 7,
    recent_days: u32 = 90,
    /// The last row tells about the commit of the selected line.
    show_summary: bool = true,
    focused: bool = true,
    style: Style = .{},
    new_style: Style = Style.default.withFg(.yellow).withBold(),
    recent_style: Style = Style.default.withFg(.cyan),
    old_style: Style = Style.default.withDim(),
    gutter_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    /// Marks the other lines of the commit.
    related_style: Style = Style.default.withBold(),

    /// The commit to show, once.
    pub fn takeOpened(self: *BlameView) ?u32;

    pub fn lineCount(self: BlameView) usize;

    /// The commit of a line.
    pub fn commitAt(self: BlameView, line: usize) ?u32;

    /// The arrow and paging keys move, `[` and `]` go to the previous and the
    /// next line of another commit, and Enter opens the commit.
    pub fn handleKey(self: *BlameView, key: Key, area: Rect) bool;

    /// A click selects a line, a double click opens its commit, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *BlameView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BlameView, area: Rect, buf: *Buffer) void;
};

pub const BlameCommit = struct {
    /// Shortened.
    id: []const u8,
    author: []const u8,
    /// Such as `3d`.
    age: []const u8 = "",
    days: u32 = 0,
    summary: []const u8 = "",
};
```
