//! `SseEventViewer`: Server-Sent Events (`text/event-stream`) inspector decoding
//! `event:`, `id:`, `retry:` headers and inline JSON `data:` payload previews.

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

pub const SseFrameEntry = struct {
    event_id: []const u8,
    event_type: []const u8 = "message",
    data_preview: []const u8,
    retry_ms: u32 = 0,
    is_error: bool = false,
};

pub const SseEventViewer = struct {
    endpoint_title: []const u8 = "SSE: /v1/kds/tickets/events",
    events: []const SseFrameEntry = &.{},
    selected: usize = 0,
    expand_requested: ?usize = null,
    show_ids: bool = true,
    show_retry: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SSE frames received",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    event_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    id_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn errorFrameCount(self: SseEventViewer) usize {
        var count: usize = 0;
        for (self.events) |ev| {
            if (ev.is_error) count += 1;
        }
        return count;
    }

    pub fn takeExpand(self: *SseEventViewer) ?usize {
        const req = self.expand_requested;
        self.expand_requested = null;
        return req;
    }

    pub fn handleKey(self: *SseEventViewer, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_ids = !self.show_ids;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_retry = !self.show_retry;
            return true;
        }
        const n = self.events.len;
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
            self.expand_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SseEventViewer, event: MouseEvent, area: Rect) bool {
        const n = self.events.len;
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
            if (next == cur) self.expand_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SseEventViewer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.events.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const err_st = self.error_danger_style.over(self.style);
        const evt_st = self.event_accent_style.over(self.style);
        const id_st = self.id_info_style.over(self.style);
        const errs = self.errorFrameCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} frames | {d} err",
                .{ n, errs },
                if (errs > 0) err_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.endpoint_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ev = self.events[idx];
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
            if (self.show_retry and ev.retry_ms > 0) {
                rem = rows.rightFmt(rem, 6, " r:{d}ms", .{ev.retry_ms}, meta, buf);
            }
            if (self.show_ids and ev.event_id.len > 0) {
                var ibuf: [20]u8 = undefined;
                const itxt = std.fmt.bufPrint(&ibuf, "#{s} ", .{ev.event_id}) catch "";
                rem = rows.left(rem, itxt, id_st, buf);
            }

            var ebuf: [24]u8 = undefined;
            const etxt = std.fmt.bufPrint(&ebuf, "[{s}] ", .{ev.event_type}) catch "";
            rem = rows.left(rem, etxt, if (ev.is_error) err_st else evt_st, buf);

            rows.cut(
                rem,
                ev.data_preview,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (ev.is_error)
                    err_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sse event viewer counts error frames and toggles ids and retry tags" {
    var sse: SseEventViewer = .{
        .events = &.{
            .{ .event_id = "901", .event_type = "ticket.fired", .data_preview = "{\"table\":12,\"course\":\"main\"}", .retry_ms = 3000 },
            .{ .event_id = "902", .event_type = "printer.jam", .data_preview = "{\"station\":\"pastry\"}", .is_error = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), sse.errorFrameCount());
    try testing.expect(sse.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sse.selected);
    try testing.expect(sse.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), sse.takeExpand());
    try testing.expect(sse.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!sse.show_ids);
    try testing.expect(sse.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!sse.show_retry);
    try testing.expect(sse.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sse.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sse.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sse, "");
    try expectRender(testing.allocator, 1, 1, SseEventViewer{}, "N");
}
