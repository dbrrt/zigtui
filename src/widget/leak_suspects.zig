//! `LeakSuspects`: monotonically growing allocation sites table with retention
//! ratio, sample backtrace frame, and 4-bucket allocation age histogram.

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

pub const LeakSuspectRow = struct {
    site_label: []const u8,
    backtrace_top: []const u8 = "",
    live_kb: u32 = 0,
    retention_pct: u8 = 0,
    age_buckets: [4]u8 = .{ 1, 2, 3, 4 },
};

pub const LeakSuspects = struct {
    title: []const u8 = "Leak Suspects",
    suspects: []const LeakSuspectRow = &.{},
    selected: usize = 0,
    trace_requested: ?usize = null,
    show_age_hist: bool = true,
    show_backtrace: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No growing allocation sites",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    leak_danger_style: Style = Style.default.withFg(.red).withBold(),
    watch_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    trace_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalRetainedKb(self: LeakSuspects) u64 {
        var sum: u64 = 0;
        for (self.suspects) |s| sum +|= s.live_kb;
        return sum;
    }

    pub fn takeTrace(self: *LeakSuspects) ?usize {
        const t = self.trace_requested;
        self.trace_requested = null;
        return t;
    }

    fn ageGlyph(level: u8) []const u8 {
        return switch (level) {
            0 => "·",
            1 => "░",
            2 => "▒",
            3 => "▓",
            else => "█",
        };
    }

    pub fn handleKey(self: *LeakSuspects, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_age_hist = !self.show_age_hist;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_backtrace = !self.show_backtrace;
            return true;
        }
        const n = self.suspects.len;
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
        if (key.is(.enter) or key.matches('t', .{})) {
            self.trace_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LeakSuspects, event: MouseEvent, area: Rect) bool {
        const n = self.suspects.len;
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
            if (next == cur) self.trace_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LeakSuspects, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.suspects.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const lk_st = self.leak_danger_style.over(self.style);
        const wt_st = self.watch_warning_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);
        const tr_st = self.trace_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}KB retained · {d} sites",
                .{ self.totalRetainedKb(), n },
                lk_st,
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
            const sp = self.suspects[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const ret: u8 = @min(sp.retention_pct, 100);
            const s_st = if (ret >= 80) lk_st else if (ret >= 45) wt_st else ok_st;
            const badge: []const u8 = if (ret >= 80) "[✕LEAK] " else if (ret >= 45) "[!GROW] " else "[~HOLD] ";

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_age_hist and rem.width > 12) {
                const slot_w: u16 = 7;
                const bx: u16 = rem.x + rem.width - slot_w;
                _ = buf.setCell(bx, y, " ", self.style);
                _ = buf.setCell(bx + 1, y, "[", trk_st);
                for (sp.age_buckets, 0..) |lv, ai| {
                    _ = buf.setCell(
                        bx + 2 + @as(u16, @intCast(ai)),
                        y,
                        ageGlyph(lv),
                        if (lv >= 3) s_st else trk_st,
                    );
                }
                _ = buf.setCell(bx + 6, y, "]", trk_st);
                rem.width -= slot_w;
            }

            rem = rows.rightFmt(rem, 6, " {d}K/{d}%", .{ sp.live_kb, ret }, s_st, buf);
            if (self.show_backtrace and sp.backtrace_top.len > 0) {
                rem = rows.rightFmt(rem, 6, " <-{s}", .{sp.backtrace_top}, tr_st, buf);
            }

            rem = rows.left(rem, badge, s_st, buf);
            rows.cut(
                rem,
                sp.site_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "leak suspects sums retained kilobytes and toggles age histogram and backtrace" {
    var ls: LeakSuspects = .{
        .title = "Leak Suspects: bistro",
        .suspects = &.{
            .{ .site_label = "OrderNote.dupe", .backtrace_top = "parseTicket", .live_kb = 1840, .retention_pct = 94, .age_buckets = .{ 1, 2, 3, 4 } },
            .{ .site_label = "MenuImg.decode", .backtrace_top = "loadCard", .live_kb = 620, .retention_pct = 58, .age_buckets = .{ 3, 3, 2, 1 } },
        },
    };
    try testing.expectEqual(@as(u64, 2460), ls.totalRetainedKb());
    try testing.expect(ls.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ls.selected);
    try testing.expect(ls.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expectEqual(@as(?usize, 1), ls.takeTrace());
    try testing.expect(ls.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!ls.show_age_hist);
    try testing.expect(ls.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!ls.show_backtrace);
    try testing.expect(ls.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ls.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ls.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ls, "");
    try expectRender(testing.allocator, 1, 1, LeakSuspects{}, "N");
}
