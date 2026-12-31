# WebsocketFrames

`WebsocketFrames`: bidirectional WebSocket frame inspector (`TEXT`, `BIN`,
`PING`, `PONG`, `CLOSE`) showing direction, mask flag, byte length, and payload.

![WebsocketFrames](../screenshots/websocket_frames.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWebsocketFrames(s: *Stage) !void {
    try s.widget(zui.net.WebsocketFrames{
        .socket_title = "WS: wss://pos.bistro.paris/v2/pass",
        .frames = &.{
            .{ .direction = .client_tx, .opcode = .text_frame, .masked = true, .payload_bytes = 46, .payload_preview = "{\"op\":\"sub\",\"station\":\"saucier\"}" },
            .{ .direction = .server_rx, .opcode = .text_frame, .masked = false, .payload_bytes = 88, .payload_preview = "{\"ticket\":418,\"status\":\"plated\"}" },
            .{ .direction = .server_rx, .opcode = .ping_frame, .masked = false, .payload_bytes = 4, .payload_preview = "hb42" },
        },
    });
}
```

## Reference

From [`src/widget/websocket_frames.zig`](../../src/widget/websocket_frames.zig).

```zig
pub const WebsocketFrames = struct {
    socket_title: []const u8 = "WS: wss://pos.bistro.paris/v2/live",
    frames: []const WebsocketFrameRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_sizes: bool = true,
    show_mask_flag: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No WebSocket frames captured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tx_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    rx_info_style: Style = Style.default.withFg(.cyan).withBold(),
    ctrl_warning_style: Style = Style.default.withFg(.yellow),
    close_danger_style: Style = Style.default.withFg(.red).withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn opcodeBadge(op: WsOpcodeKind) []const u8;

    pub fn totalBytes(self: WebsocketFrames) u64;

    pub fn takeInspect(self: *WebsocketFrames) ?usize;

    pub fn handleKey(self: *WebsocketFrames, key: Key) bool;

    pub fn handleMouse(self: *WebsocketFrames, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WebsocketFrames, area: Rect, buf: *Buffer) void;
};

pub const WsDirection = enum {
    client_tx,
    server_rx,
};

pub const WsOpcodeKind = enum {
    text_frame,
    binary_frame,
    ping_frame,
    pong_frame,
    close_frame,
};

pub const WebsocketFrameRow = struct {
    direction: WsDirection = .server_rx,
    opcode: WsOpcodeKind = .text_frame,
    masked: bool = false,
    payload_bytes: u32 = 0,
    payload_preview: []const u8,
};
```
