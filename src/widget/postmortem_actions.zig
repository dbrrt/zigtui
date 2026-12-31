//! `PostmortemActions`: follow-up remediation tracker classifying `prevent`,
//! `detect`, and `mitigate` action items with owner and SLA due date.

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

pub const RemediationClass = enum {
    prevent,
    detect,
    mitigate,
};

pub const ActionItemStatus = enum {
    open,
    in_progress,
    overdue,
    done,
};

pub const PostmortemActionRow = struct {
    ticket_id: []const u8,
    title: []const u8,
    owner: []const u8 = "sre",
    sla_due: []const u8 = "7d",
    category: RemediationClass = .prevent,
    status: ActionItemStatus = .open,
};

pub const PostmortemActions = struct {
    review_title: []const u8 = "Postmortem Follow-Ups",
    items: []const PostmortemActionRow = &.{},
    selected: usize = 0,
    open_ticket_requested: ?usize = null,
    show_owners: bool = true,
    show_sla_dates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No postmortem action items",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    prog_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    overdue_danger_style: Style = Style.default.withFg(.red).withBold(),
    cat_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn classTag(c: RemediationClass) []const u8 {
        return switch (c) {
            .prevent => "[PRV] ",
            .detect => "[DET] ",
            .mitigate => "[MIT] ",
        };
    }

    pub fn statusTag(s: ActionItemStatus) []const u8 {
        return switch (s) {
            .done => "[✓DONE] ",
            .in_progress => "[▸WIP]  ",
            .overdue => "[!LATE] ",
            .open => "[·OPEN] ",
        };
    }

    pub fn overdueCount(self: PostmortemActions) usize {
        var count: usize = 0;
        for (self.items) |it| {
            if (it.status == .overdue) count += 1;
        }
        return count;
    }

    pub fn takeOpenTicket(self: *PostmortemActions) ?usize {
        const o = self.open_ticket_requested;
        self.open_ticket_requested = null;
        return o;
    }

    pub fn handleKey(self: *PostmortemActions, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_owners = !self.show_owners;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_sla_dates = !self.show_sla_dates;
            return true;
        }
        const n = self.items.len;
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
            self.open_ticket_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PostmortemActions, event: MouseEvent, area: Rect) bool {
        const n = self.items.len;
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
            if (next == cur) self.open_ticket_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PostmortemActions, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.items.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const don_st = self.done_success_style.over(self.style);
        const wip_st = self.prog_warning_style.over(self.style);
        const lat_st = self.overdue_danger_style.over(self.style);
        const cat_st = self.cat_info_style.over(self.style);
        const late = self.overdueCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} items · {d} overdue",
                .{ n, late },
                if (late > 0) lat_st else don_st,
                buf,
            );
            rows.cut(hdr, self.review_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const it = self.items[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (it.status) {
                .done => don_st,
                .in_progress => wip_st,
                .overdue => lat_st,
                .open => meta,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_sla_dates) {
                rem = rows.rightFmt(rem, 6, " due:{s}", .{it.sla_due}, s_st, buf);
            }
            if (self.show_owners) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{it.owner}, meta, buf);
            }

            rem = rows.left(rem, classTag(it.category), cat_st, buf);
            rem = rows.left(rem, statusTag(it.status), s_st, buf);
            rem = rows.left(rem, it.ticket_id, meta, buf);
            rem = rows.left(rem, " ", self.style, buf);
            rows.cut(
                rem,
                it.title,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "postmortem actions counts overdue items and toggles owners and sla dates" {
    var pa: PostmortemActions = .{
        .review_title = "PIR-402 Action Items",
        .items = &.{
            .{ .ticket_id = "SRE-91", .title = "Cap PG pool per pod", .owner = "kenji", .sla_due = "-2d", .category = .prevent, .status = .overdue },
            .{ .ticket_id = "SRE-94", .title = "Alert on queue > 80ms", .owner = "sara", .sla_due = "5d", .category = .detect, .status = .in_progress },
        },
    };
    try testing.expectEqual(@as(usize, 1), pa.overdueCount());
    try testing.expect(pa.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pa.selected);
    try testing.expect(pa.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), pa.takeOpenTicket());
    try testing.expect(pa.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!pa.show_owners);
    try testing.expect(pa.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!pa.show_sla_dates);
    try testing.expect(pa.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), pa.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    pa.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pa, "");
    try expectRender(testing.allocator, 1, 1, PostmortemActions{}, "N");
}
