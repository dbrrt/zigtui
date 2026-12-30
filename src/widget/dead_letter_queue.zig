//! `DeadLetterQueue`: failed queue messages with retry counts, error reasons,
//! age, and replay or purge requests.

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

pub const DeadLetterAction = enum { inspect, replay, purge };

pub const DeadLetter = struct {
    id: []const u8,
    queue: []const u8 = "",
    reason: []const u8 = "",
    retries: u16 = 0,
    age_ms: u64 = 0,
};

pub const DeadLetterQueue = struct {
    items: []const DeadLetter = &.{},
    show_header: bool = true,
    show_queue: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "Dead-letter queue is empty",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: DeadLetterAction, index: usize };

    /// Pending `.inspect`, `.replay`, or `.purge` request, once.
    pub fn takeRequest(self: *DeadLetterQueue) ?Request {
        return rows.take(&self.request);
    }

    fn bodyArea(self: DeadLetterQueue, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// `r` replays, `x`/Delete purges, and Enter inspects the selected message.
    pub fn handleKey(self: *DeadLetterQueue, key: Key, area: Rect) bool {
        if (!self.focused or self.items.len == 0) return false;
        const cur = @min(self.selected, self.items.len - 1);
        if (key.is(.enter)) {
            self.request = .{ .action = .inspect, .index = cur };
            return true;
        }
        if (key.matches('r', .{})) {
            self.request = .{ .action = .replay, .index = cur };
            return true;
        }
        if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .action = .purge, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.items.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *DeadLetterQueue, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, self.bodyArea(area), self.items.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .inspect, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: DeadLetterQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 10, "{d} dead", .{self.items.len}, self.danger_style.over(self.style), buf);
            rows.cut(hdr, "dead-letter queue", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.items.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const id_w = @max(@as(u16, 6), rows.widest(self.items, "id", 10));
        const q_w = if (self.show_queue) rows.widest(self.items, "queue", 12) else 0;

        var it = rows.visible(self, self.items.len, body);
        while (it.next()) |row| {
            const msg = self.items[row.index];
            const current = row.index == @min(self.selected, self.items.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            var rest = rows.left(row.rect, "✗ ", self.danger_style.over(base), buf);
            rest = rows.column(rest, msg.id, id_w, self.header_style.over(base), buf);
            if (q_w > 0) {
                rest = rows.column(rest, msg.queue, q_w, row_meta, buf);
            }
            if (msg.age_ms > 0) {
                var a_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(msg.age_ms, &a_buf), 10, row_meta, buf);
            }
            rest = rows.rightFmt(rest, 10, "×{d}", .{msg.retries}, self.warning_style.over(base), buf);
            rows.cut(rest, msg.reason, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dead letter queue renders failed messages and emits replay request" {
    var dlq: DeadLetterQueue = .{
        .items = &.{
            .{ .id = "msg-91", .queue = "receipts", .reason = "printer offline", .retries = 5, .age_ms = 120_000 },
            .{ .id = "msg-94", .queue = "webhooks", .reason = "HTTP 502", .retries = 3, .age_ms = 45_000 },
        },
    };
    try expectRender(
        testing.allocator,
        50,
        3,
        dlq,
        \\dead-letter queue                           2 dead
        \\✗ msg-91 receipts printer offline        ×5 2m 00s
        \\✗ msg-94 webhooks HTTP 502                  ×3 45s
        ,
    );
    const area: Rect = .init(0, 0, 50, 3);
    try testing.expect(dlq.handleKey(.{ .code = .{ .char = 'r' } }, area));
    const req = dlq.takeRequest().?;
    try testing.expectEqual(DeadLetterAction.replay, req.action);
    try expectRender(testing.allocator, 0, 0, dlq, "");
    try expectRender(testing.allocator, 1, 1, DeadLetterQueue{}, "D");
}
