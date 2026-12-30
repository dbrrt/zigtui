//! `WebhookLog`: outbound webhook deliveries with HTTP status, event name,
//! retry count, latency, and `r` to replay a delivery.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const WebhookDelivery = struct {
    event: []const u8,
    target: []const u8 = "",
    /// HTTP status code, or `0` when the connection timed out or failed.
    status: u16 = 200,
    attempt: u8 = 1,
    duration_ms: u64 = 0,
};

pub const WebhookLog = struct {
    deliveries: []const WebhookDelivery = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No webhook deliveries",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    event_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, replay: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *WebhookLog) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects the payload and response, and `r` replays the delivery.
    pub fn handleKey(self: *WebhookLog, key: Key, area: Rect) bool {
        const n = self.deliveries.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('r', .{})) {
            self.request = .{ .replay = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *WebhookLog, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.deliveries.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: WebhookLog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.deliveries.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const events = rows.widest(self.deliveries, "event", area.width / 3);
        var it = rows.visible(self, self.deliveries.len, area);
        while (it.next()) |row| {
            const d = self.deliveries[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.deliveries.len - 1), buf);
            const meta = self.meta_style.over(base);
            var code_buf: [16]u8 = undefined;
            const badge, const badge_st = if (d.status >= 200 and d.status < 300)
                .{ std.fmt.bufPrint(&code_buf, "✓ {d} ", .{d.status}) catch "✓ 200 ", self.ok_style.over(base) }
            else if (d.status >= 300 and d.status < 500)
                .{ std.fmt.bufPrint(&code_buf, "! {d} ", .{d.status}) catch "! 400 ", self.warning_style.over(base) }
            else if (d.status >= 500 and d.status < 600)
                .{ std.fmt.bufPrint(&code_buf, "✗ {d} ", .{d.status}) catch "✗ 500 ", self.danger_style.over(base) }
            else
                .{ "✗ ERR ", self.danger_style.over(base) };

            var rest = rows.left(row.rect, badge, badge_st, buf);
            rest = rows.column(rest, d.event, events, self.event_style.over(base), buf);
            if (d.duration_ms > 0) {
                var dur_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(d.duration_ms, &dur_buf), 8, meta, buf);
            }
            if (d.attempt > 1) {
                rest = rows.rightFmt(rest, 6, "{d}×", .{d.attempt}, self.warning_style.over(base), buf);
            }
            rows.cut(rest, d.target, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "webhook status codes, retries and replay" {
    var log: WebhookLog = .{ .deliveries = &.{
        .{ .event = "order.paid", .target = "pos.example/hooks", .status = 200, .duration_ms = 84 },
        .{ .event = "table.booked", .target = "crm.example/hooks", .status = 502, .attempt = 3, .duration_ms = 1_200 },
        .{ .event = "shift.closed", .target = "payroll.example", .status = 0, .attempt = 2 },
    } };
    try expectRender(testing.allocator, 48, 3, log,
        \\✓ 200 order.paid   pos.example/hooks        84ms
        \\✗ 502 table.booked crm.example/hooks       3× 1s
        \\✗ ERR shift.closed payroll.example            2×
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(log.handleKey(.{ .code = .down }, area));
    try testing.expect(log.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(WebhookLog.Request{ .replay = 1 }, log.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, log, "");
    try expectRender(testing.allocator, 1, 1, WebhookLog{}, "N");
}
