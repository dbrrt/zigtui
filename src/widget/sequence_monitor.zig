//! `SequenceMonitor`: auto-increment and sequence exhaustion table ranking `%`
//! of `i32`/`i64` maximum consumed, daily burn rate, and days-to-wrap warning.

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

pub const DbSequenceWidth = enum {
    int32,
    int64,
};

pub const SequenceUsageRow = struct {
    sequence_name: []const u8,
    width: DbSequenceWidth = .int32,
    used_pct: u8 = 12,
    burn_per_day_label: []const u8 = "1.4M/d",
    days_left: u16 = 420,
};

pub const SequenceMonitor = struct {
    title: []const u8 = "Sequence Exhaustion Watch",
    warn_used_pct: u8 = 75,
    crit_used_pct: u8 = 90,
    sequences: []const SequenceUsageRow = &.{},
    selected: usize = 0,
    upgrade_requested: ?usize = null,
    show_burn_rate: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No database sequences tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    width_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn criticalCount(self: SequenceMonitor) usize {
        var count: usize = 0;
        for (self.sequences) |sq| {
            if (sq.used_pct >= self.warn_used_pct) count += 1;
        }
        return count;
    }

    pub fn takeUpgrade(self: *SequenceMonitor) ?usize {
        const u = self.upgrade_requested;
        self.upgrade_requested = null;
        return u;
    }

    pub fn handleKey(self: *SequenceMonitor, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_burn_rate = !self.show_burn_rate;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.sequences.len;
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
            self.upgrade_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SequenceMonitor, event: MouseEvent, area: Rect) bool {
        const n = self.sequences.len;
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
            if (next == cur) self.upgrade_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SequenceMonitor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.sequences.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.safe_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const crt_st = self.crit_danger_style.over(self.style);
        const wid_st = self.width_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const crits = self.criticalCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} seq · {d} risk",
                .{ n, crits },
                if (crits > 0) crt_st else ok_st,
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
            const sq = self.sequences[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = std.math.clamp(sq.used_pct, 0, 100);
            const row_st = if (pct >= self.crit_used_pct)
                crt_st
            else if (pct >= self.warn_used_pct)
                wrn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, row_st, buf);
            if (self.show_burn_rate) {
                rem = rows.rightFmt(rem, 6, " {s} ({d}d)", .{ sq.burn_per_day_label, sq.days_left }, meta, buf);
            }
            if (self.show_bars and rem.width >= 14) {
                const filled: usize = (@as(usize, pct) * 6 + 50) / 100;
                var bbuf: [24]u8 = undefined;
                var pos: usize = 0;
                bbuf[pos] = ' ';
                pos += 1;
                var bi: usize = 0;
                while (bi < 6) : (bi += 1) {
                    const g = if (bi < filled) "█" else "░";
                    @memcpy(bbuf[pos .. pos + g.len], g);
                    pos += g.len;
                }
                rem = rows.right(rem, bbuf[0..pos], 8, if (pct > 0) row_st else trk_st, buf);
            }

            rem = rows.left(
                rem,
                switch (sq.width) {
                    .int32 => "[i32] ",
                    .int64 => "[i64] ",
                },
                wid_st,
                buf,
            );
            rows.cut(
                rem,
                sq.sequence_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sequence monitor counts sequences near wraparound and requests upgrade" {
    var sm: SequenceMonitor = .{
        .sequences = &.{
            .{ .sequence_name = "order_lines_id_seq", .width = .int32, .used_pct = 92, .burn_per_day_label = "4.2M/d", .days_left = 41 },
            .{ .sequence_name = "audit_events_id_seq", .width = .int64, .used_pct = 1, .burn_per_day_label = "9.5M/d", .days_left = 9999 },
        },
    };
    try testing.expectEqual(@as(usize, 1), sm.criticalCount());
    try testing.expect(sm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sm.selected);
    try testing.expect(sm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), sm.takeUpgrade());
    try testing.expect(sm.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!sm.show_burn_rate);
    try testing.expect(sm.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!sm.show_bars);
    try testing.expect(sm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sm, "");
    try expectRender(testing.allocator, 1, 1, SequenceMonitor{}, "N");
}
