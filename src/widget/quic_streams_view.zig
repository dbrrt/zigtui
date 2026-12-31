//! `QuicStreamsView`: multiplexed HTTP/3 QUIC connection pane tracking stream
//! IDs, congestion window (`cwnd`), smoothed RTT, packet loss, and `0-RTT` flag.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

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

    pub fn dirTag(d: QuicStreamDir) []const u8 {
        return switch (d) {
            .bidi_client => "BIDI",
            .uni_server => "UNI ",
            .control_qpack => "QPCK",
        };
    }

    pub fn lossyStreamCount(self: QuicStreamsView) usize {
        var count: usize = 0;
        for (self.streams) |st| {
            if (st.loss_permille >= self.warn_loss_permille) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *QuicStreamsView) ?usize {
        const req = self.inspect_requested;
        self.inspect_requested = null;
        return req;
    }

    pub fn handleKey(self: *QuicStreamsView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_cwnd = !self.show_cwnd;
            return true;
        }
        if (key.matches('z', .{})) {
            self.show_zero_rtt = !self.show_zero_rtt;
            return true;
        }
        const n = self.streams.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *QuicStreamsView, event: MouseEvent, area: Rect) bool {
        const n = self.streams.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: QuicStreamsView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.streams.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.healthy_success_style.over(self.style);
        const wrn_st = self.loss_warning_style.over(self.style);
        const stm_st = self.stream_info_style.over(self.style);
        const zrt_st = self.zrtt_accent_style.over(self.style);
        const lossy = self.lossyStreamCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} str | {d} lossy",
                .{ n, lossy },
                if (lossy > 0) wrn_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.conn_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const st = self.streams[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_lossy = st.loss_permille >= self.warn_loss_permille;
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            rem = rows.rightFmt(
                rem,
                6,
                " {d}ms/{d}.{d}%",
                .{ st.rtt_ms, st.loss_permille / 10, st.loss_permille % 10 },
                if (is_lossy) wrn_st else ok_st,
                buf,
            );
            if (self.show_cwnd) {
                rem = rows.rightFmt(rem, 6, " cw:{d}K", .{st.cwnd_kib}, meta, buf);
            }
            if (self.show_zero_rtt and st.zero_rtt) {
                rem = rows.right(rem, " 0RTT", 6, zrt_st, buf);
            }

            var sbuf: [24]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "#{d:<2} {s} ", .{ st.stream_id, dirTag(st.direction) }) catch "";
            rem = rows.left(rem, stxt, stm_st, buf);

            rows.cut(
                rem,
                st.path_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "quic streams view counts lossy streams and toggles cwnd and zero-rtt" {
    var qs: QuicStreamsView = .{
        .streams = &.{
            .{ .stream_id = 0, .path_label = "POST /v1/orders", .direction = .bidi_client, .cwnd_kib = 128, .rtt_ms = 14, .loss_permille = 0, .zero_rtt = true },
            .{ .stream_id = 4, .path_label = "GET /v1/menu/photos", .direction = .bidi_client, .cwnd_kib = 42, .rtt_ms = 68, .loss_permille = 24 },
        },
    };
    try testing.expectEqual(@as(usize, 1), qs.lossyStreamCount());
    try testing.expect(qs.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), qs.selected);
    try testing.expect(qs.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), qs.takeInspect());
    try testing.expect(qs.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!qs.show_cwnd);
    try testing.expect(qs.handleKey(.{ .code = .{ .char = 'z' } }));
    try testing.expect(!qs.show_zero_rtt);
    try testing.expect(qs.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), qs.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    qs.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, qs, "");
    try expectRender(testing.allocator, 1, 1, QuicStreamsView{}, "N");
}
