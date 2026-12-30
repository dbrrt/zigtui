# LinePicker

`LinePicker`: a hunk of a diff of which only some lines are taken, as with
`git add --patch` but line by line.

![LinePicker](../screenshots/line_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLinePicker(s: *Stage) !void {
    const picked = try s.once([_]bool{ false, true, true, false, false, true, false, false });
    try s.widget(zui.git.LinePicker{
        .selected = 2,
        .picked = picked,
        .lines = &.{
            .{ .text = "fn serve(order: Order) !void {" },
            .{ .text = "    try carry(order);", .kind = .removed },
            .{ .text = "    try carry(order.soup);", .kind = .added },
            .{ .text = "    std.debug.print(\"here\", .{});", .kind = .added },
            .{ .text = "    order.done = true;" },
            .{ .text = "    try report(order);", .kind = .added },
            .{ .text = "}" },
        },
    });
}
```

## Reference

From [`src/widget/line_picker.zig`](../../src/widget/line_picker.zig).

```zig
pub const LinePicker = struct {
    lines: []const PickLine = &.{},
    /// Whether each line is taken, in memory of the caller, as long as
    /// `lines`. It says nothing for lines of context.
    picked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    done: bool = false,
    focused: bool = true,
    style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    context_style: Style = Style.default.withDim(),
    mark_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether Enter was pressed, once.
    pub fn takeDone(self: *LinePicker) bool;

    pub fn count(self: LinePicker) usize;

    /// Up and Down go to the next changed line. Space takes a line, `b` its
    /// block of changes and `a` all, or takes them back.
    pub fn handleKey(self: *LinePicker, key: Key, area: Rect) bool;

    /// A click takes a line or gives it back, and the wheel scrolls.
    pub fn handleMouse(self: *LinePicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LinePicker, area: Rect, buf: *Buffer) void;
};

pub const PickLine = struct {
    kind: enum { context, added, removed } = .context,
    text: []const u8,
};
```
