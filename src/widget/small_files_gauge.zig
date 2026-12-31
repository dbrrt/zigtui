//! `SmallFilesGauge`: partition Parquet/ORC file-size distribution flagging
//! small-file fragmentation (`< 16MB`) and estimated bin-pack compaction gain.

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

pub const PartitionFilesRow = struct {
    partition_key: []const u8,
    file_count: u32 = 420,
    avg_file_mb: u16 = 8,
    small_pct: u8 = 72,
    est_target_files: u16 = 16,
};

pub const SmallFilesGauge = struct {
    table_title: []const u8 = "Small-Files Audit: lake.kds_events",
    target_file_mb: u16 = 128,
    warn_small_pct: u8 = 50,
    partitions: []const PartitionFilesRow = &.{},
    selected: usize = 0,
    optimize_requested: ?usize = null,
    show_binpack_est: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lakehouse partitions scanned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green),
    fragmented_danger_style: Style = Style.default.withFg(.red).withBold(),
    pack_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn fragmentedCount(self: SmallFilesGauge) usize {
        var count: usize = 0;
        for (self.partitions) |pt| {
            if (pt.small_pct >= self.warn_small_pct) count += 1;
        }
        return count;
    }

    pub fn takeOptimize(self: *SmallFilesGauge) ?usize {
        const o = self.optimize_requested;
        self.optimize_requested = null;
        return o;
    }

    pub fn handleKey(self: *SmallFilesGauge, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_binpack_est = !self.show_binpack_est;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.partitions.len;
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
            self.optimize_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SmallFilesGauge, event: MouseEvent, area: Rect) bool {
        const n = self.partitions.len;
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
            if (next == cur) self.optimize_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SmallFilesGauge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.partitions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.healthy_success_style.over(self.style);
        const frg_st = self.fragmented_danger_style.over(self.style);
        const pck_st = self.pack_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const frags = self.fragmentedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "goal {d}MB · {d} frag",
                .{ self.target_file_mb, frags },
                if (frags > 0) frg_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.table_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pt = self.partitions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const spct = std.math.clamp(pt.small_pct, 0, 100);
            const is_frag = spct >= self.warn_small_pct;
            const row_st = if (is_frag) frg_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " ~{d}MB", .{pt.avg_file_mb}, row_st, buf);
            if (self.show_binpack_est) {
                rem = rows.rightFmt(rem, 6, " {d}▸{d}f", .{ pt.file_count, pt.est_target_files }, pck_st, buf);
            }
            if (self.show_bars and rem.width >= 14) {
                const filled: usize = (@as(usize, spct) * 6 + 50) / 100;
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

            rem = rows.left(
                rem,
                if (is_frag) "[!FRAG] " else "[✓PACK] ",
                row_st,
                buf,
            );
            rows.cut(
                rem,
                pt.partition_key,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "small files gauge flags fragmented partitions and requests binpack optimize" {
    var sf: SmallFilesGauge = .{
        .partitions = &.{
            .{ .partition_key = "dt=2026-04-20", .file_count = 1480, .avg_file_mb = 3, .small_pct = 94, .est_target_files = 35 },
            .{ .partition_key = "dt=2026-04-19", .file_count = 32, .avg_file_mb = 124, .small_pct = 6, .est_target_files = 31 },
        },
    };
    try testing.expectEqual(@as(usize, 1), sf.fragmentedCount());
    try testing.expect(sf.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sf.selected);
    try testing.expect(sf.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), sf.takeOptimize());
    try testing.expect(sf.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!sf.show_binpack_est);
    try testing.expect(sf.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!sf.show_bars);
    try testing.expect(sf.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sf.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sf.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sf, "");
    try expectRender(testing.allocator, 1, 1, SmallFilesGauge{}, "N");
}
