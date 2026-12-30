# ThreadList

`ThreadList`: threads of a debugged process with their state, top stack
frame, stop reason, and Enter to switch the active thread.

![ThreadList](../screenshots/thread_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawThreadList(s: *Stage) !void {
    try s.widget(zui.dev.ThreadList{
        .selected = 0,
        .threads = &.{
            .{ .id = 1, .name = "main", .state = .paused, .frame = "pay.closeTable", .reason = "breakpoint", .is_current = true },
            .{ .id = 2, .name = "orders", .state = .running, .frame = "queue.popTicket" },
            .{ .id = 5, .name = "printer", .state = .waiting, .frame = "net.readSocket", .reason = "poll" },
            .{ .id = 8, .name = "photos", .state = .crashed, .frame = "resizeCover", .reason = "SIGSEGV" },
        },
    });
}
```

## Reference

From [`src/widget/thread_list.zig`](../../src/widget/thread_list.zig).

```zig
pub const ThreadList = struct {
    threads: []const ThreadInfo = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    current_style: Style = Style.default.withFg(.yellow).withBold(),
    running_style: Style = Style.default.withFg(.green),
    paused_style: Style = Style.default.withFg(.cyan),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { select: usize, toggle_pause: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ThreadList) ?Request;

    /// Enter switches the active thread, and Space pauses or resumes it.
    pub fn handleKey(self: *ThreadList, key: Key, area: Rect) bool;

    /// A click moves the cursor, a double click switches the active thread,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *ThreadList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ThreadList, area: Rect, buf: *Buffer) void;
};

pub const ThreadInfo = struct {
    id: u32,
    name: []const u8 = "",
    state: enum { paused, running, waiting, crashed } = .paused,
    frame: []const u8 = "",
    reason: []const u8 = "",
    is_current: bool = false,
};
```
