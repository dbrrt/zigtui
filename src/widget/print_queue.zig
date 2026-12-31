//! `PrintQueue`: CUPS/IPP print jobs and thermal printers table showing page
//! progress, paper/ribbon alerts, and pause/cancel job triggers.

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

pub const PrintJobState = enum {
    printing,
    queued,
    paused_alert,
    fault_paper_ink,
};

pub const PrintJobRow = struct {
    job_id: []const u8,
    printer_doc: []const u8,
    pages_done: u16 = 0,
    pages_total: u16 = 1,
    alert_note: []const u8 = "",
    state: PrintJobState = .queued,
};

pub const PrintQueue = struct {
    title: []const u8 = "CUPS / IPP Print Queue",
    jobs: []const PrintJobRow = &.{},
    selected: usize = 0,
    cancel_or_pause_requested: ?usize = null,
    show_pages: bool = true,
    show_alerts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CUPS/IPP print jobs queued",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    printing_success_style: Style = Style.default.withFg(.green).withBold(),
    queued_info_style: Style = Style.default.withFg(.cyan),
    paused_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fault_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: PrintJobState) []const u8 {
        return switch (st) {
            .printing => "PRINT",
            .queued => "QUEUE",
            .paused_alert => "HOLD ",
            .fault_paper_ink => "FAULT",
        };
    }

    pub fn alertCount(self: PrintQueue) usize {
        var count: usize = 0;
        for (self.jobs) |j| {
            if (j.state == .paused_alert or j.state == .fault_paper_ink or j.alert_note.len > 0) {
                count += 1;
            }
        }
        return count;
    }

    pub fn takeJobAction(self: *PrintQueue) ?usize {
        const req = self.cancel_or_pause_requested;
        self.cancel_or_pause_requested = null;
        return req;
    }

    pub fn handleKey(self: *PrintQueue, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_pages = !self.show_pages;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_alerts = !self.show_alerts;
            return true;
        }
        const n = self.jobs.len;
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
            self.cancel_or_pause_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PrintQueue, event: MouseEvent, area: Rect) bool {
        const n = self.jobs.len;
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
            if (next == cur) self.cancel_or_pause_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PrintQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.jobs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const prt_st = self.printing_success_style.over(self.style);
        const que_st = self.queued_info_style.over(self.style);
        const hld_st = self.paused_warning_style.over(self.style);
        const flt_st = self.fault_danger_style.over(self.style);
        const alerts = self.alertCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} jobs ({d} alert)",
                .{ n, alerts },
                if (alerts > 0) flt_st else prt_st,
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
            const j = self.jobs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (j.state) {
                .printing => prt_st,
                .queued => que_st,
                .paused_alert => hld_st,
                .fault_paper_ink => flt_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{stateBadge(j.state)}, s_st, buf);

            if (self.show_pages) {
                rem = rows.rightFmt(rem, 6, " {d}/{d}p", .{ j.pages_done, @max(j.pages_total, 1) }, meta, buf);
            }

            if (self.show_alerts and j.alert_note.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{j.alert_note}, flt_st, buf);
            }

            rem = rows.left(rem, j.job_id, meta, buf);
            rem = rows.left(rem, " ", meta, buf);

            rows.cut(
                rem,
                j.printer_doc,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "print queue flags printer faults and toggles pages and alerts" {
    var pq: PrintQueue = .{
        .jobs = &.{
            .{ .job_id = "#412", .printer_doc = "expo-line: T14 chit", .pages_done = 1, .pages_total = 1, .state = .printing },
            .{ .job_id = "#413", .printer_doc = "bar-epson: T08 bill", .pages_done = 0, .pages_total = 2, .alert_note = "PAPER", .state = .fault_paper_ink },
        },
    };
    try testing.expectEqual(@as(usize, 1), pq.alertCount());
    try testing.expect(pq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pq.selected);
    try testing.expect(pq.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), pq.takeJobAction());
    try testing.expect(pq.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!pq.show_pages);
    try testing.expect(pq.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!pq.show_alerts);
    try testing.expect(pq.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), pq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    pq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pq, "");
    try expectRender(testing.allocator, 1, 1, PrintQueue{}, "N");
}
