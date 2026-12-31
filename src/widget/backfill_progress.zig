//! `BackfillProgress`: historical partition backfill tracker with date-chunk
//! completion bar, done/total partitions, worker concurrency, and ETA readout.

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

pub const BackfillJobRow = struct {
    target_model: []const u8,
    date_window: []const u8 = "2025-Q4",
    done_chunks: u16 = 45,
    total_chunks: u16 = 90,
    workers: u8 = 8,
    eta_label: []const u8 = "14m",
    failed_chunks: u16 = 0,
};

pub const BackfillProgress = struct {
    title: []const u8 = "Historical Backfills",
    backfills: []const BackfillJobRow = &.{},
    selected: usize = 0,
    pause_requested: ?usize = null,
    show_workers: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No partition backfills in flight",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalFailedChunks(self: BackfillProgress) u32 {
        var sum: u32 = 0;
        for (self.backfills) |bf| sum +|= bf.failed_chunks;
        return sum;
    }

    pub fn takePause(self: *BackfillProgress) ?usize {
        const p = self.pause_requested;
        self.pause_requested = null;
        return p;
    }

    pub fn handleKey(self: *BackfillProgress, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('w', .{})) {
            self.show_workers = !self.show_workers;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.backfills.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.pause_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BackfillProgress, event: MouseEvent, area: Rect) bool {
        const n = self.backfills.len;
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
            if (next == cur) self.pause_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BackfillProgress, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.backfills.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.done_success_style.over(self.style);
        const act_st = self.active_info_style.over(self.style);
        const err_st = self.failed_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const errs = self.totalFailedChunks();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} jobs · {d} err",
                .{ n, errs },
                if (errs > 0) err_st else act_st,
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
            const bf = self.backfills[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const denom: u32 = @max(@as(u32, bf.total_chunks), 1);
            const pct: usize = @intCast(@min((@as(u64, bf.done_chunks) * 100) / denom, 100));
            const row_st = if (bf.failed_chunks > 0)
                err_st
            else if (bf.done_chunks >= bf.total_chunks and bf.total_chunks > 0)
                ok_st
            else
                act_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{bf.eta_label}, row_st, buf);
            rem = rows.rightFmt(rem, 6, " {d}/{d}", .{ bf.done_chunks, bf.total_chunks }, row_st, buf);
            if (self.show_workers) {
                rem = rows.rightFmt(rem, 6, " {d}w", .{bf.workers}, meta, buf);
            }
            if (self.show_bars and rem.width >= 14) {
                const filled: usize = (pct * 6 + 50) / 100;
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
                rem = rows.right(rem, bbuf[0..pos], 8, if (filled > 0) row_st else trk_st, buf);
            }

            var tbuf: [56]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "{s} [{s}]", .{ bf.target_model, bf.date_window }) catch bf.target_model;
            rows.cut(
                rem,
                ttxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "backfill progress sums failed chunks and toggles workers and bars" {
    var bp: BackfillProgress = .{
        .backfills = &.{
            .{ .target_model = "fct_dish_margins", .date_window = "2025-H2", .done_chunks = 148, .total_chunks = 180, .workers = 12, .eta_label = "8m" },
            .{ .target_model = "fct_wine_pairings", .date_window = "2026-Q1", .done_chunks = 62, .total_chunks = 90, .workers = 6, .eta_label = "err", .failed_chunks = 2 },
        },
    };
    try testing.expectEqual(@as(u32, 2), bp.totalFailedChunks());
    try testing.expect(bp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bp.selected);
    try testing.expect(bp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), bp.takePause());
    try testing.expect(bp.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!bp.show_workers);
    try testing.expect(bp.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!bp.show_bars);
    try testing.expect(bp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bp, "");
    try expectRender(testing.allocator, 1, 1, BackfillProgress{}, "N");
}
