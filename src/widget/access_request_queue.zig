//! `AccessRequestQueue`: just-in-time privilege elevation inbox showing
//! requester, target role, TTL duration, ticket link, and approve/deny actions.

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

pub const AccessVerdict = enum {
    pending,
    approved,
    denied,
};

pub const AccessDecisionEvent = struct {
    index: usize,
    approved: bool,
};

pub const AccessRequestRow = struct {
    requester: []const u8,
    target_role: []const u8,
    ttl_label: []const u8 = "1h",
    ticket_ref: []const u8 = "INC-1",
    verdict: AccessVerdict = .pending,
};

pub const AccessRequestQueue = struct {
    inbox_title: []const u8 = "JIT Access Inbox",
    requests: []const AccessRequestRow = &.{},
    selected: usize = 0,
    decision_requested: ?AccessDecisionEvent = null,
    show_tickets: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No pending access requests",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    approved_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    denied_danger_style: Style = Style.default.withFg(.red).withBold(),
    role_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pendingCount(self: AccessRequestQueue) usize {
        var count: usize = 0;
        for (self.requests) |rq| {
            if (rq.verdict == .pending) count += 1;
        }
        return count;
    }

    pub fn takeDecision(self: *AccessRequestQueue) ?AccessDecisionEvent {
        const d = self.decision_requested;
        self.decision_requested = null;
        return d;
    }

    pub fn handleKey(self: *AccessRequestQueue, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_tickets = !self.show_tickets;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_durations = !self.show_durations;
            return true;
        }
        const n = self.requests.len;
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
        if (key.is(.enter) or key.matches('a', .{})) {
            self.decision_requested = .{ .index = cur, .approved = true };
            return true;
        }
        if (key.matches('x', .{})) {
            self.decision_requested = .{ .index = cur, .approved = false };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AccessRequestQueue, event: MouseEvent, area: Rect) bool {
        const n = self.requests.len;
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
            if (next == cur) self.decision_requested = .{ .index = cur, .approved = true };
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: AccessRequestQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.requests.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const app_st = self.approved_success_style.over(self.style);
        const pnd_st = self.pending_warning_style.over(self.style);
        const den_st = self.denied_danger_style.over(self.style);
        const rol_st = self.role_info_style.over(self.style);
        const pend = self.pendingCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} pending [a:ok x:deny]",
                .{pend},
                if (pend > 0) pnd_st else app_st,
                buf,
            );
            rows.cut(hdr, self.inbox_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rq = self.requests[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const v_st = switch (rq.verdict) {
                .pending => pnd_st,
                .approved => app_st,
                .denied => den_st,
            };
            const v_tag = switch (rq.verdict) {
                .pending => "[!WAIT] ",
                .approved => "[✓GRNT] ",
                .denied => "[✕DENY] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_durations) {
                rem = rows.rightFmt(rem, 6, " ttl:{s}", .{rq.ttl_label}, meta, buf);
            }
            if (self.show_tickets) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{rq.ticket_ref}, meta, buf);
            }

            rem = rows.left(rem, v_tag, v_st, buf);
            var rbuf: [56]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, "@{s} ▸ {s}", .{ rq.requester, rq.target_role }) catch rq.requester;
            rows.cut(
                rem,
                rtxt,
                if (is_sel) self.selected_style.over(self.style) else rol_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "access request queue counts pending requests and emits approve or deny decisions" {
    var aq: AccessRequestQueue = .{
        .requests = &.{
            .{ .requester = "kenji", .target_role = "rds-prod-rw", .ttl_label = "45m", .ticket_ref = "INC-402", .verdict = .pending },
            .{ .requester = "sara", .target_role = "k8s-exec", .ttl_label = "30m", .ticket_ref = "OPS-21", .verdict = .approved },
        },
    };
    try testing.expectEqual(@as(usize, 1), aq.pendingCount());
    try testing.expect(aq.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expectEqual(@as(?AccessDecisionEvent, .{ .index = 0, .approved = true }), aq.takeDecision());
    try testing.expect(aq.handleKey(.{ .code = .down }));
    try testing.expect(aq.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(@as(?AccessDecisionEvent, .{ .index = 1, .approved = false }), aq.takeDecision());
    try testing.expect(aq.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!aq.show_tickets);
    try testing.expect(aq.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!aq.show_durations);
    try testing.expect(aq.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), aq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    aq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, aq, "");
    try expectRender(testing.allocator, 1, 1, AccessRequestQueue{}, "N");
}
