# RequestList

`RequestList`: HTTP requests with their answers, and when each one ran
compared to the others.

![RequestList](../screenshots/request_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRequestList(s: *Stage) !void {
    try s.widget(zui.net.RequestList{
        .selected = 2,
        .requests = &.{
            .{ .url = "/menu/today", .status = 200, .bytes = 18_400, .start_ms = 0, .ms = 42 },
            .{ .url = "/menu/photos/ramen", .status = 304, .start_ms = 45, .ms = 12 },
            .{ .method = "POST", .url = "/orders", .status = 201, .bytes = 310, .start_ms = 60, .ms = 180 },
            .{ .method = "PATCH", .url = "/orders/214", .status = 409, .bytes = 96, .start_ms = 250, .ms = 35 },
            .{ .method = "DELETE", .url = "/tables/7/lock", .status = 503, .bytes = 88, .start_ms = 250, .ms = 140 },
            .{ .url = "/kitchen/live", .start_ms = 300, .ms = 160 },
        },
    });
}
```

## Reference

From [`src/widget/request_list.zig`](../../src/widget/request_list.zig).

```zig
pub const RequestList = struct {
    requests: []const HttpRequest = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    moved_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red),
    bar_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *RequestList) ?usize;

    /// Enter opens a request.
    pub fn handleKey(self: *RequestList, key: Key, area: Rect) bool;

    /// A double click opens a request, and the wheel scrolls.
    pub fn handleMouse(self: *RequestList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RequestList, area: Rect, buf: *Buffer) void;
};

pub const HttpRequest = struct {
    method: []const u8 = "GET",
    url: []const u8,
    /// Null while it waits, 0 when there was no answer.
    status: ?u16 = null,
    bytes: ?u64 = null,
    /// Milliseconds from the start of the recording.
    start_ms: u64 = 0,
    ms: u64 = 0,
};

/// The color that a method has in lists.
pub fn methodColor(method: []const u8) Color;
```
