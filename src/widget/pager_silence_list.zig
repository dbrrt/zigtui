//! `PagerSilenceList`: active alert mute rules table showing matcher labels,
//! creator, reason ticket reference, muted alert count, and expiry countdown.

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

pub const PagerSilenceRow = struct {
    matcher_expr: []const u8,
    creator: []const u8 = "oncall",
    ticket_ref: []const u8 = "INC-1",
    expires_in: []const u8 = "45m",
    muted_alerts: u16 = 0,
    expiring_soon: bool = false,
};

pub const PagerSilenceList = struct {
    title: []const u8 = "Active Pager Silences",
    silences: []const PagerSilenceRow = &.{},
    selected: usize = 0,
    expire_requested: ?usize = null,
    show_tickets: bool = true,
    show_creators: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active alert silences",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    expiring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    heavy_danger_style: Style = Style.default.withFg(.red).withBold(),
    matcher_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalMutedAlerts(self: PagerSilenceList) u64 {
        var sum: u64 = 0;
        for (self.silences) |sl| sum +|= sl.muted_alerts;
        return sum;
    }

    pub fn takeExpire(self: *PagerSilenceList) ?usize {
        const e = self.expire_requested;
        self.expire_requested = null;
        return e;
    }

    pub fn handleKey(self: *PagerSilenceList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_tickets = !self.show_tickets;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_creators = !self.show_creators;
            return true;
        }
        const n = self.silences.len;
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
        if (key.is(.enter) or key.matches('x', .{})) {
            self.expire_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PagerSilenceList, event: MouseEvent, area: Rect) bool {
        const n = self.silences.len;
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
            if (next == cur) self.expire_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PagerSilenceList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.silences.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const exp_st = self.expiring_warning_style.over(self.style);
        const hvy_st = self.heavy_danger_style.over(self.style);
        const mat_st = self.matcher_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} rules · {d} muted",
                .{ n, self.totalMutedAlerts() },
                mat_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sl = self.silences[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const row_st = if (sl.muted_alerts >= 10) hvy_st else if (sl.expiring_soon) exp_st else act_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " exp:{s}", .{sl.expires_in}, if (sl.expiring_soon) exp_st else act_st, buf);
            if (self.show_creators) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{sl.creator}, meta, buf);
            }
            if (self.show_tickets) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{sl.ticket_ref}, meta, buf);
            }

            var mbuf: [16]u8 = undefined;
            const mtxt = std.fmt.bufPrint(&mbuf, "[~{d:>2}m] ", .{@min(sl.muted_alerts, 99)}) catch "[~M] ";
            rem = rows.left(rem, mtxt, row_st, buf);
            rows.cut(
                rem,
                sl.matcher_expr,
                if (is_sel) self.selected_style.over(self.style) else mat_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pager silence list sums muted alerts and expires silence rules" {
    var ps: PagerSilenceList = .{
        .title = "Silences: bistro-pager",
        .silences = &.{
            .{ .matcher_expr = "host=~oven-n04.*", .creator = "kenji", .ticket_ref = "OPS-18", .expires_in = "8m", .muted_alerts = 3, .expiring_soon = true },
            .{ .matcher_expr = "job=menu-reindex", .creator = "sara", .ticket_ref = "OPS-21", .expires_in = "2h", .muted_alerts = 12, .expiring_soon = false },
        },
    };
    try testing.expectEqual(@as(u64, 15), ps.totalMutedAlerts());
    try testing.expect(ps.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ps.selected);
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(@as(?usize, 1), ps.takeExpire());
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!ps.show_tickets);
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!ps.show_creators);
    try testing.expect(ps.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ps.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ps.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ps, "");
    try expectRender(testing.allocator, 1, 1, PagerSilenceList{}, "N");
}
