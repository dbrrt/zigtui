# QuicStreamsView

`QuicStreamsView`: multiplexed HTTP/3 QUIC connection pane tracking stream
IDs, congestion window (`cwnd`), smoothed RTT, packet loss, and `0-RTT` flag.

![QuicStreamsView](../screenshots/quic_streams_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQuicStreamsView(s: *Stage) !void {
    try s.widget(zui.net.QuicStreamsView{
        .conn_title = "HTTP/3 QUIC Streams (BBRv2)",
        .streams = &.{
            .{ .stream_id = 0, .path_label = "POST /v1/orders", .direction = .bidi_client, .cwnd_kib = 128, .rtt_ms = 14, .loss_permille = 0, .zero_rtt = true },
            .{ .stream_id = 3, .path_label = "QPACK encoder", .direction = .control_qpack, .cwnd_kib = 128, .rtt_ms = 14, .loss_permille = 0 },
            .{ .stream_id = 4, .path_label = "GET /v1/menu/photos", .direction = .bidi_client, .cwnd_kib = 42, .rtt_ms = 68, .loss_permille = 24 },
        },
    });
}
```

## Reference

From [`src/widget/quic_streams_view.zig`](../../src/widget/quic_streams_view.zig).

```zig
pub const QuicStreamsView = struct {
    conn_title: []const u8 = "HTTP/3 QUIC Streams (BBRv2)",
    warn_loss_permille: u16 = 10,
    streams: []const QuicStreamRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_cwnd: bool = true,
    show_zero_rtt: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No multiplexed QUIC streams",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green),
    loss_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stream_info_style: Style = Style.default.withFg(.cyan),
    zrtt_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn dirTag(d: QuicStreamDir) []const u8;

    pub fn lossyStreamCount(self: QuicStreamsView) usize;

    pub fn takeInspect(self: *QuicStreamsView) ?usize;

    pub fn handleKey(self: *QuicStreamsView, key: Key) bool;

    pub fn handleMouse(self: *QuicStreamsView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QuicStreamsView, area: Rect, buf: *Buffer) void;
};

pub const QuicStreamDir = enum {
    bidi_client,
    uni_server,
    control_qpack,
};

pub const QuicStreamRow = struct {
    stream_id: u32,
    path_label: []const u8,
    direction: QuicStreamDir = .bidi_client,
    cwnd_kib: u16 = 64,
    rtt_ms: u16 = 18,
    loss_permille: u16 = 0,
    zero_rtt: bool = false,
};
```
