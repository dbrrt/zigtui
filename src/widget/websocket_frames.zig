//! `WebsocketFrames`: bidirectional WebSocket frame inspector (`TEXT`, `BIN`,
//! `PING`, `PONG`, `CLOSE`) showing direction, mask flag, byte length, and payload.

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

    pub fn opcodeBadge(op: WsOpcodeKind) []const u8 {
        return switch (op) {
            .text_frame => "TEXT ",
            .binary_frame => "BIN  ",
            .ping_frame => "PING ",
            .pong_frame => "PONG ",
            .close_frame => "CLOSE",
        };
    }

    pub fn totalBytes(self: WebsocketFrames) u64 {
        var sum: u64 = 0;
        for (self.frames) |fr| {
            sum +|= fr.payload_bytes;
        }
        return sum;
    }

    pub fn takeInspect(self: *WebsocketFrames) ?usize {
        const req = self.inspect_requested;
        self.inspect_requested = null;
        return req;
    }

    pub fn handleKey(self: *WebsocketFrames, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_sizes = !self.show_sizes;
            return true;
        }
        if (key.matches('m', .{})) {
            self.show_mask_flag = !self.show_mask_flag;
            return true;
        }
        const n = self.frames.len;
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

    pub fn handleMouse(self: *WebsocketFrames, event: MouseEvent, area: Rect) bool {
        const n = self.frames.len;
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

    pub fn render(self: WebsocketFrames, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.frames.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const tx_st = self.tx_accent_style.over(self.style);
        const rx_st = self.rx_info_style.over(self.style);
        const ctl_st = self.ctrl_warning_style.over(self.style);
        const cls_st = self.close_danger_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d}f | {d}B", .{ n, self.totalBytes() }, ok_st, buf);
            rows.cut(hdr, self.socket_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const fr = self.frames[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_sizes) {
                rem = rows.rightFmt(rem, 6, " {d}B", .{fr.payload_bytes}, meta, buf);
            }
            if (self.show_mask_flag) {
                rem = rows.right(rem, if (fr.masked) " [M]" else " [U]", 6, meta, buf);
            }

            const dir_txt = switch (fr.direction) {
                .client_tx => "▲TX ",
                .server_rx => "▼RX ",
            };
            rem = rows.left(rem, dir_txt, if (fr.direction == .client_tx) tx_st else rx_st, buf);

            const op_st = switch (fr.opcode) {
                .text_frame => ok_st,
                .binary_frame => rx_st,
                .ping_frame, .pong_frame => ctl_st,
                .close_frame => cls_st,
            };
            rem = rows.left(rem, opcodeBadge(fr.opcode), op_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                fr.payload_preview,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (fr.opcode == .close_frame)
                    cls_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "websocket frames sums payload bytes and toggles sizes and mask tags" {
    var wf: WebsocketFrames = .{
        .frames = &.{
            .{ .direction = .client_tx, .opcode = .text_frame, .masked = true, .payload_bytes = 42, .payload_preview = "{\"op\":\"sub\",\"room\":\"pass\"}" },
            .{ .direction = .server_rx, .opcode = .close_frame, .masked = false, .payload_bytes = 18, .payload_preview = "1001 Going Away" },
        },
    };
    try testing.expectEqual(@as(u64, 60), wf.totalBytes());
    try testing.expect(wf.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wf.selected);
    try testing.expect(wf.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wf.takeInspect());
    try testing.expect(wf.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!wf.show_sizes);
    try testing.expect(wf.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!wf.show_mask_flag);
    try testing.expect(wf.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wf.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wf.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wf, "");
    try expectRender(testing.allocator, 1, 1, WebsocketFrames{}, "N");
}
