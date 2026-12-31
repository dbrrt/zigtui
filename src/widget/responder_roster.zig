//! `ResponderRoster`: active incident war-room roles card (`Commander`,
//! `Comms`, `Ops Lead`, `Scribe`) with paging ack state and handoff countdown.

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

pub const PagingAckState = enum {
    active,
    paged,
    acked,
    handoff_due,
};

pub const ResponderRoleRow = struct {
    role_title: []const u8,
    responder_handle: []const u8,
    handoff_in: []const u8 = "2h15m",
    state: PagingAckState = .active,
};

pub const ResponderRoster = struct {
    incident_id: []const u8 = "INC-402 Responders",
    roles: []const ResponderRoleRow = &.{},
    selected: usize = 0,
    page_requested: ?usize = null,
    show_handoff_timers: bool = true,
    show_ack_badges: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No incident roles assigned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    handoff_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    paged_danger_style: Style = Style.default.withFg(.red).withBold(),
    acked_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn ackBadge(s: PagingAckState) []const u8 {
        return switch (s) {
            .active => " [✓ON]   ",
            .paged => " [!PAGED]",
            .acked => " [▸ACK]  ",
            .handoff_due => " [~HAND] ",
        };
    }

    pub fn unackedCount(self: ResponderRoster) usize {
        var count: usize = 0;
        for (self.roles) |rl| {
            if (rl.state == .paged) count += 1;
        }
        return count;
    }

    pub fn takePage(self: *ResponderRoster) ?usize {
        const p = self.page_requested;
        self.page_requested = null;
        return p;
    }

    pub fn handleKey(self: *ResponderRoster, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_handoff_timers = !self.show_handoff_timers;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_ack_badges = !self.show_ack_badges;
            return true;
        }
        const n = self.roles.len;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.page_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ResponderRoster, event: MouseEvent, area: Rect) bool {
        const n = self.roles.len;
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
            if (next == cur) self.page_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ResponderRoster, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.roles.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const hnd_st = self.handoff_warning_style.over(self.style);
        const pgd_st = self.paged_danger_style.over(self.style);
        const ack_st = self.acked_info_style.over(self.style);
        const unacked = self.unackedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} roles · {d} paging",
                .{ n, unacked },
                if (unacked > 0) pgd_st else act_st,
                buf,
            );
            rows.cut(hdr, self.incident_id, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rl = self.roles[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (rl.state) {
                .active => act_st,
                .paged => pgd_st,
                .acked => ack_st,
                .handoff_due => hnd_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_handoff_timers) {
                rem = rows.rightFmt(rem, 6, " rot:{s}", .{rl.handoff_in}, meta, buf);
            }
            if (self.show_ack_badges) {
                rem = rows.right(rem, ackBadge(rl.state), 6, s_st, buf);
            }

            var rbuf: [20]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, "{s:<11} ", .{rl.role_title}) catch rl.role_title;
            rem = rows.left(
                rem,
                rtxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rem = rows.left(rem, "@", meta, buf);
            rows.cut(rem, rl.responder_handle, ack_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "responder roster tracks unacknowledged pages and toggles handoff timers" {
    var rr: ResponderRoster = .{
        .incident_id = "INC-88 Roster",
        .roles = &.{
            .{ .role_title = "Commander", .responder_handle = "camille", .handoff_in = "1h40m", .state = .active },
            .{ .role_title = "Ops Lead", .responder_handle = "kenji", .handoff_in = "15m", .state = .paged },
        },
    };
    try testing.expectEqual(@as(usize, 1), rr.unackedCount());
    try testing.expect(rr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rr.selected);
    try testing.expect(rr.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), rr.takePage());
    try testing.expect(rr.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!rr.show_handoff_timers);
    try testing.expect(rr.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!rr.show_ack_badges);
    try testing.expect(rr.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rr, "");
    try expectRender(testing.allocator, 1, 1, ResponderRoster{}, "N");
}
