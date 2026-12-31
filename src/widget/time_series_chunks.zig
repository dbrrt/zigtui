//! `TimeSeriesChunks`: hypertable/TSDB chunk timeline showing compressed vs
//! uncompressed ratios, storage tiering (`NVMe`/`S3`), and retention cutoff.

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

pub const TsChunkTier = enum {
    hot_uncompressed,
    warm_columnar,
    cold_object_store,
    expiring_retention,
};

pub const TsChunkRow = struct {
    chunk_window: []const u8,
    tier: TsChunkTier = .warm_columnar,
    compressed_mb: u32 = 120,
    ratio_x10: u16 = 94,
    points_label: []const u8 = "18M",
};

pub const TimeSeriesChunks = struct {
    hypertable_title: []const u8 = "TSDB Chunks: oven_telemetry",
    retention_policy: []const u8 = "90d",
    chunks: []const TsChunkRow = &.{},
    selected: usize = 0,
    compress_requested: ?usize = null,
    show_ratios: bool = true,
    show_point_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No time-series chunks materialized",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    compressed_success_style: Style = Style.default.withFg(.green),
    hot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cold_info_style: Style = Style.default.withFg(.cyan),
    expiring_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn uncompressedCount(self: TimeSeriesChunks) usize {
        var count: usize = 0;
        for (self.chunks) |ck| {
            if (ck.tier == .hot_uncompressed) count += 1;
        }
        return count;
    }

    pub fn totalCompressedMb(self: TimeSeriesChunks) u64 {
        var sum: u64 = 0;
        for (self.chunks) |ck| sum +|= ck.compressed_mb;
        return sum;
    }

    pub fn takeCompress(self: *TimeSeriesChunks) ?usize {
        const c = self.compress_requested;
        self.compress_requested = null;
        return c;
    }

    pub fn handleKey(self: *TimeSeriesChunks, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('x', .{})) {
            self.show_ratios = !self.show_ratios;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_point_counts = !self.show_point_counts;
            return true;
        }
        const n = self.chunks.len;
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
            self.compress_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TimeSeriesChunks, event: MouseEvent, area: Rect) bool {
        const n = self.chunks.len;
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
            if (next == cur) self.compress_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TimeSeriesChunks, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.chunks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cmp_st = self.compressed_success_style.over(self.style);
        const hot_st = self.hot_warning_style.over(self.style);
        const cld_st = self.cold_info_style.over(self.style);
        const exp_st = self.expiring_danger_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}MB · keep {s}",
                .{ self.totalCompressedMb(), self.retention_policy },
                cmp_st,
                buf,
            );
            rows.cut(hdr, self.hypertable_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ck = self.chunks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const t_st = switch (ck.tier) {
                .hot_uncompressed => hot_st,
                .warm_columnar => cmp_st,
                .cold_object_store => cld_st,
                .expiring_retention => exp_st,
            };
            const t_tag = switch (ck.tier) {
                .hot_uncompressed => "[▲HOT]  ",
                .warm_columnar => "[✓COL]  ",
                .cold_object_store => "[●S3]   ",
                .expiring_retention => "[~DROP] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}MB", .{ck.compressed_mb}, t_st, buf);
            if (self.show_ratios) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}.{d}x",
                    .{ ck.ratio_x10 / 10, ck.ratio_x10 % 10 },
                    if (ck.ratio_x10 >= 50) cmp_st else meta,
                    buf,
                );
            }
            if (self.show_point_counts) {
                rem = rows.rightFmt(rem, 6, " {s}pt", .{ck.points_label}, meta, buf);
            }

            rem = rows.left(rem, t_tag, t_st, buf);
            rows.cut(
                rem,
                ck.chunk_window,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "time series chunks sums compressed megabytes and counts hot chunks" {
    var ts: TimeSeriesChunks = .{
        .chunks = &.{
            .{ .chunk_window = "2026-04-20 (today)", .tier = .hot_uncompressed, .compressed_mb = 640, .ratio_x10 = 10, .points_label = "22M" },
            .{ .chunk_window = "2026-04-19", .tier = .warm_columnar, .compressed_mb = 68, .ratio_x10 = 96, .points_label = "24M" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ts.uncompressedCount());
    try testing.expectEqual(@as(u64, 708), ts.totalCompressedMb());
    try testing.expect(ts.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ts.selected);
    try testing.expect(ts.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ts.takeCompress());
    try testing.expect(ts.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expect(!ts.show_ratios);
    try testing.expect(ts.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!ts.show_point_counts);
    try testing.expect(ts.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ts.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ts.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ts, "");
    try expectRender(testing.allocator, 1, 1, TimeSeriesChunks{}, "N");
}
