//! `MilestoneCard`: forge milestone summary showing due date, open/closed
//! issue counts, completion bar, and burndown delta.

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

pub const MilestoneIssueRow = struct {
    number: u32,
    title: []const u8,
    closed: bool = false,
    assignee: []const u8 = "",
};

pub const MilestoneCard = struct {
    title: []const u8 = "Milestone v1.0",
    due_date: []const u8 = "2026-05-01",
    open_count: u16 = 0,
    closed_count: u16 = 0,
    burndown_delta: i16 = 0,
    issues: []const MilestoneIssueRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_assignees: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    open_warning_style: Style = Style.default.withFg(.yellow),
    late_danger_style: Style = Style.default.withFg(.red).withBold(),
    due_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn completionPct(self: MilestoneCard) u8 {
        const tot: u32 = @as(u32, self.closed_count) +| @as(u32, self.open_count);
        if (tot == 0) return 0;
        return @intCast(@min((@as(u32, self.closed_count) * 100) / tot, 100));
    }

    pub fn takeOpen(self: *MilestoneCard) ?usize {
        const o = self.open_requested;
        self.open_requested = null;
        return o;
    }

    pub fn handleKey(self: *MilestoneCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_assignees = !self.show_assignees;
            return true;
        }
        const n = self.issues.len;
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
        if (key.is(.enter) or key.matches('o', .{})) {
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MilestoneCard, event: MouseEvent, area: Rect) bool {
        const n = self.issues.len;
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
            const top_rows: u16 = @min(area.height, @as(u16, @intFromBool(self.show_header)) + 1);
            const body = rows.below(area, top_rows);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.open_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MilestoneCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const don_st = self.done_success_style.over(self.style);
        const opn_st = self.open_warning_style.over(self.style);
        const lat_st = self.late_danger_style.over(self.style);
        const due_st = self.due_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const pct = self.completionPct();
        var cur_y: u16 = 0;

        if (self.show_header and cur_y < area.height) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(hdr, 6, "due {s}", .{self.due_date}, due_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (cur_y < area.height) {
            var bar_row = rows.rowRect(area, cur_y);
            const sign: []const u8 = if (self.burndown_delta >= 0) "+" else "";
            bar_row = rows.rightFmt(
                bar_row,
                6,
                " {d}% ({d}c/{d}o {s}{d}/wk)",
                .{ pct, self.closed_count, self.open_count, sign, self.burndown_delta },
                if (self.burndown_delta < 0) lat_st else don_st,
                buf,
            );
            const bw: u16 = @min(bar_row.width, 16);
            const filled: u16 = @intCast((@as(u32, pct) * bw) / 100);
            var bx: u16 = 0;
            while (bx < bw) : (bx += 1) {
                _ = buf.setCell(
                    bar_row.x + bx,
                    bar_row.y,
                    if (bx < filled) "█" else "░",
                    if (bx < filled) don_st else trk_st,
                );
            }
            cur_y += 1;
        }

        const n = self.issues.len;
        if (n == 0 or cur_y >= area.height) return;

        const body = rows.below(area, cur_y);
        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const is = self.issues[idx];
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
            if (self.show_assignees and is.assignee.len > 0) {
                rem = rows.rightFmt(rem, 4, " @{s}", .{is.assignee}, meta, buf);
            }

            rem = rows.left(
                rem,
                if (is.closed) "[✓] " else "[•] ",
                if (is.closed) don_st else opn_st,
                buf,
            );
            var ibuf: [16]u8 = undefined;
            const itxt = std.fmt.bufPrint(&ibuf, "#{d} ", .{is.number}) catch "";
            rem = rows.left(rem, itxt, due_st, buf);

            rows.cut(
                rem,
                is.title,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "milestone card computes completion percentage and opens milestone issues" {
    var mc: MilestoneCard = .{
        .title = "Autumn Tasting v2.0",
        .closed_count = 18,
        .open_count = 6,
        .burndown_delta = 4,
        .issues = &.{
            .{ .number = 301, .title = "Finalize truffle jus reduction", .closed = true, .assignee = "auguste" },
            .{ .number = 309, .title = "Calibrate pastry oven steam", .closed = false, .assignee = "marie" },
        },
    };
    try testing.expectEqual(@as(u8, 75), mc.completionPct());
    try testing.expect(mc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mc.selected);
    try testing.expect(mc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mc.takeOpen());
    try testing.expect(mc.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!mc.show_assignees);
    try testing.expect(mc.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), mc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    mc.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, mc, "");
    try expectRender(testing.allocator, 1, 1, MilestoneCard{}, "M");
}
