//! `BatchThroughput`: continuous-batching monitor plotting concurrent in-flight
//! sequences against aggregate generation `tok/s`.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ThroughputSample = struct {
    concurrent_seqs: u16,
    aggregate_tps: f64,
};

pub const BatchThroughput = struct {
    title: []const u8 = "Continuous Batching",
    samples: []const ThroughputSample = &.{},
    selected: usize = 0,
    show_seqs: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No batch throughput samples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tps_success_style: Style = Style.default.withFg(.green),
    seq_info_style: Style = Style.default.withFg(.cyan),
    peak_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    cursor_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    fn cleanTps(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 999_999.0) else 0.0;
    }

    pub fn peakIndex(self: BatchThroughput) ?usize {
        if (self.samples.len == 0) return null;
        var best_i: usize = 0;
        var best_v: f64 = cleanTps(self.samples[0].aggregate_tps);
        for (self.samples[1..], 1..) |s, idx| {
            const v = cleanTps(s.aggregate_tps);
            if (v > best_v) {
                best_v = v;
                best_i = idx;
            }
        }
        return best_i;
    }

    pub fn peakTps(self: BatchThroughput) f64 {
        const idx = self.peakIndex() orelse return 0.0;
        return cleanTps(self.samples[idx].aggregate_tps);
    }

    pub fn handleKey(self: *BatchThroughput, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_seqs = !self.show_seqs;
            return true;
        }
        const n = self.samples.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BatchThroughput, event: MouseEvent, area: Rect) bool {
        const n = self.samples.len;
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
            const rel_x: usize = event.col - area.x;
            const w: usize = @max(@as(usize, area.width), 1);
            self.selected = @min((rel_x * n) / w, n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: BatchThroughput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.samples.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pk_i = self.peakIndex() orelse 0;
        const cur_s = self.samples[sel];
        const tps_st = self.tps_success_style.over(self.style);
        const seq_st = self.seq_info_style.over(self.style);
        const pk_st = self.peak_accent_style.over(self.style);
        const ax_st = self.axis_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var cbuf: [16]u8 = undefined;
            var pbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}seq {s}tok/s (pk:{s})",
                .{
                    cur_s.concurrent_seqs,
                    format.compact(cleanTps(cur_s.aggregate_tps), &cbuf),
                    format.compact(self.peakTps(), &pbuf),
                },
                tps_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const has_seq_strip = self.show_seqs and body.height > 2;
        const plot_h: u16 = body.height -| @intFromBool(has_seq_strip);
        const plot_area: Rect = .init(body.x, body.y, body.width, plot_h);

        const max_tps = @max(self.peakTps(), 1.0);
        var max_seq: u16 = 1;
        for (self.samples) |s| max_seq = @max(max_seq, s.concurrent_seqs);

        if (!plot_area.isEmpty()) {
            const bar_h: u16 = if (plot_area.height > 1) plot_area.height - 1 else 1;
            var col: u16 = 0;
            while (col < plot_area.width) : (col += 1) {
                const idx: usize = @min((@as(usize, col) * n) / @max(@as(usize, plot_area.width), 1), n - 1);
                const s = self.samples[idx];
                const ratio = std.math.clamp(cleanTps(s.aggregate_tps) / max_tps, 0.0, 1.0);
                const filled: u16 = @max(@as(u16, 1), @as(u16, @intFromFloat(@round(ratio * @as(f64, @floatFromInt(bar_h))))));
                const is_pk = (idx == pk_i);

                var r: u16 = 0;
                while (r < bar_h) : (r += 1) {
                    const from_bot = bar_h - 1 - r;
                    if (from_bot < filled) {
                        _ = buf.setCell(
                            plot_area.x + col,
                            plot_area.y + r,
                            if (is_pk and from_bot + 1 == filled) "◆" else "█",
                            if (is_pk) pk_st else tps_st,
                        );
                    }
                }

                if (plot_area.height > 1) {
                    const is_cur = (idx == sel) and self.focused;
                    _ = buf.setCell(
                        plot_area.x + col,
                        plot_area.bottom() - 1,
                        if (is_cur) "▲" else "─",
                        if (is_cur) self.cursor_style.over(self.style) else ax_st,
                    );
                }
            }
        }

        if (has_seq_strip) {
            var srow = rows.rowRect(body, body.height - 1);
            srow = rows.left(srow, "SEQ ", seq_st, buf);
            srow = rows.rightFmt(srow, 4, " {d}", .{cur_s.concurrent_seqs}, seq_st, buf);
            const shades = [4][]const u8{ "░", "▒", "▓", "█" };
            const denom: f64 = @floatFromInt(max_seq);
            var c: u16 = 0;
            while (c < srow.width) : (c += 1) {
                const idx: usize = @min((@as(usize, c) * n) / @max(@as(usize, srow.width), 1), n - 1);
                const ratio = std.math.clamp(@as(f64, @floatFromInt(self.samples[idx].concurrent_seqs)) / denom, 0.0, 1.0);
                const s_idx: usize = @min(@as(usize, @intFromFloat(@round(ratio * 3.0))), 3);
                _ = buf.setCell(srow.x + c, srow.y, shades[s_idx], seq_st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "batch throughput finds peak aggregate tok/s and toggles sequence strip" {
    var bt: BatchThroughput = .{
        .title = "Continuous Batching",
        .samples = &.{
            .{ .concurrent_seqs = 4, .aggregate_tps = 310.0 },
            .{ .concurrent_seqs = 16, .aggregate_tps = 1120.0 },
            .{ .concurrent_seqs = 32, .aggregate_tps = 1940.0 },
            .{ .concurrent_seqs = 48, .aggregate_tps = 1780.0 },
        },
    };
    try testing.expectEqual(@as(?usize, 2), bt.peakIndex());
    try testing.expectEqual(@as(f64, 1940.0), bt.peakTps());
    try testing.expect(bt.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), bt.selected);
    try testing.expect(bt.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!bt.show_seqs);
    try testing.expect(bt.handleMouse(.{ .col = 40, .row = 2, .button = .left, .action = .press }, .init(0, 0, 52, 6)));
    try testing.expectEqual(@as(usize, 3), bt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 6));
    defer buf.deinit();
    bt.render(.init(0, 0, 52, 6), &buf);
    try expectRender(testing.allocator, 0, 0, bt, "");
    try expectRender(testing.allocator, 1, 1, BatchThroughput{}, "N");
}
