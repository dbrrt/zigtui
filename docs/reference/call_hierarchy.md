# CallHierarchy

`CallHierarchy`: callers or callees of a function, indented by depth with
each call site and repeat count.

![CallHierarchy](../screenshots/call_hierarchy.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCallHierarchy(s: *Stage) !void {
    try s.widget(zui.code.CallHierarchy{
        .root = "totalBill",
        .selected = 1,
        .nodes = &.{
            .{ .symbol = "closeTable", .file = "src/pay.zig", .line = 44, .calls = 2 },
            .{ .symbol = "handleKey", .file = "src/app.zig", .line = 91, .depth = 1 },
            .{ .symbol = "splitCheck", .file = "src/pay.zig", .line = 112 },
            .{ .symbol = "printReceipt", .file = "src/print.zig", .line = 18, .calls = 3 },
        },
    });
}
```

## Reference

From [`src/widget/call_hierarchy.zig`](../../src/widget/call_hierarchy.zig).

```zig
pub const CallHierarchy = struct {
    root: []const u8 = "",
    direction: enum { incoming, outgoing } = .incoming,
    nodes: []const CallNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    root_style: Style = Style.default.withFg(.yellow).withBold(),
    symbol_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { jump: usize, flip_direction };

    /// What the user asked for, once.
    pub fn takeRequest(self: *CallHierarchy) ?Request;

    /// Tab or `m` switches between callers and callees, and Enter jumps to the
    /// selected call site.
    pub fn handleKey(self: *CallHierarchy, key: Key, area: Rect) bool;

    /// Clicking the header switches direction, a double click on a node jumps
    /// to it, and the wheel scrolls.
    pub fn handleMouse(self: *CallHierarchy, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CallHierarchy, area: Rect, buf: *Buffer) void;
};

pub const CallNode = struct {
    symbol: []const u8,
    file: []const u8 = "",
    line: u32 = 0,
    depth: u8 = 0,
    calls: u32 = 1,
};
```
