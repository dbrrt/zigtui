# CallStack

`CallStack`: the calls that led here, the innermost first. Runs of frames
from libraries are folded into one row.

![CallStack](../screenshots/call_stack.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCallStack(s: *Stage) !void {
    try s.widget(zui.dev.CallStack{
        .frames = &.{
            .{ .function = "carry", .place = "src/orders.zig:31" },
            .{ .function = "serve", .place = "src/orders.zig:12" },
            .{ .function = "Io.Group.spawn", .library = true },
            .{ .function = "Io.Threaded.worker", .library = true },
            .{ .function = "Thread.entry", .library = true },
            .{ .function = "openKitchen", .place = "src/kitchen.zig:88" },
            .{ .function = "main", .place = "src/main.zig:19" },
        },
    });
}
```

## Reference

From [`src/widget/call_stack.zig`](../../src/widget/call_stack.zig).

```zig
pub const CallStack = struct {
    frames: []const StackFrame = &.{},
    /// Counted in rows, see `frameAt`.
    selected: usize = 0,
    offset: usize = 0,
    /// Show frames of libraries one by one.
    show_library: bool = false,
    /// Index into `frames`.
    opened: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    number_style: Style = Style.default.withDim(),
    place_style: Style = Style.default.withFg(.cyan),
    library_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The frame to show, once.
    pub fn takeOpened(self: *CallStack) ?usize;

    /// The first frame of a row.
    pub fn frameAt(self: CallStack, row: usize) ?usize;

    /// Enter opens a frame, or unfolds a run of them. `l` shows and hides
    /// the frames of libraries.
    pub fn handleKey(self: *CallStack, key: Key, area: Rect) bool;

    /// A click selects, a double click opens or unfolds, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *CallStack, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CallStack, area: Rect, buf: *Buffer) void;
};

pub const StackFrame = struct {
    function: []const u8,
    /// Such as `src/orders.zig:31`.
    place: []const u8 = "",
    /// It is not code of the program itself.
    library: bool = false,
};
```
