//! `StemLeafPlot`: classic stem-and-leaf tabular distribution preserving exact
//! significant digits alongside cumulative stem counts.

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

pub const StemLeafPlot = struct {
    title: []const u8 = "Stem & Leaf",
    values: []const f64 = &.{},
    /// Unit represented by each stem (`10` means `2 | 4` = `24`).
    stem_unit: f64 = 10,
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No values",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stem_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    leaf_info_style: Style = Style.default.withFg(.green),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const max_stems = 32;

    const StemBucket = struct {
        stem: i32,
        digit_counts: [10]u8 = .{0} ** 10,
        total: u16 = 0,
    };

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    fn safeUnit(u: f64) f64 {
        if (!std.math.isFinite(u) or !(u > 0.001)) return 10.0;
        return std.math.clamp(u, 0.01, 1e5);
    }

    fn buildStems(self: StemLeafPlot, out: *[max_stems]StemBucket) usize {
        if (self.values.len == 0) return 0;
        const unit = safeUnit(self.stem_unit);
        const leaf_unit = unit / 10.0;

        var min_s: i32 = std.math.maxInt(i32);
        var max_s: i32 = std.math.minInt(i32);
        const lim = @min(self.values.len, 512);
        for (self.values[0..lim]) |raw| {
            const scaled = std.math.clamp(@floor(clean(raw) / unit), -9_999, 9_999);
            const s: i32 = @intFromFloat(scaled);
            min_s = @min(min_s, s);
            max_s = @max(max_s, s);
        }
        if (min_s > max_s) return 0;
        const span_u: usize = @intCast(@min(@as(i64, max_s) - @as(i64, min_s) + 1, max_stems));
        for (0..span_u) |i| {
            out[i] = .{ .stem = min_s + @as(i32, @intCast(i)) };
        }
        for (self.values[0..lim]) |raw| {
            const v = clean(raw);
            const s_f = std.math.clamp(@floor(v / unit), -9_999, 9_999);
            const s: i32 = @intFromFloat(s_f);
            const idx_i = @as(i64, s) - @as(i64, min_s);
            if (idx_i < 0 or idx_i >= span_u) continue;
            const idx: usize = @intCast(idx_i);
            const rem = @abs(v - @as(f64, @floatFromInt(s)) * unit);
            const d: usize = @min(@as(usize, @intFromFloat(@floor(rem / leaf_unit))), 9);
            out[idx].digit_counts[d] +|= 1;
            out[idx].total +|= 1;
        }
        return span_u;
    }

    fn bodyArea(self: StemLeafPlot, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *StemLeafPlot, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        var buckets: [max_stems]StemBucket = undefined;
        const count = self.buildStems(&buckets);
        return rows.handleKey(self, key, count, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *StemLeafPlot, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        var buckets: [max_stems]StemBucket = undefined;
        const count = self.buildStems(&buckets);
        return rows.handleMouse(self, event, self.bodyArea(area), count) != .none;
    }

    pub fn render(self: StemLeafPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var buckets: [max_stems]StemBucket = undefined;
        const n_stems = self.buildStems(&buckets);
        if (n_stems == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var ubuf: [24]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "n={d} unit={s}",
                .{ self.values.len, format.compact(safeUnit(self.stem_unit), &ubuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        const sel = @min(self.selected, n_stems - 1);
        var it = rows.visible(self, n_stems, body);
        while (it.next()) |row| {
            const b = buckets[row.index];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);

            var sbuf: [16]u8 = undefined;
            const stxt = if (b.stem < 0)
                std.fmt.bufPrint(&sbuf, "-{d}", .{@abs(b.stem)}) catch "?"
            else
                std.fmt.bufPrint(&sbuf, "{d}", .{@abs(b.stem)}) catch "?";

            var r = row.rect;
            r = rows.rightFmt(r, 6, "({d})", .{b.total}, self.meta_style.over(base), buf);
            r = rows.leftFmt(r, "{s:>4}", .{stxt}, self.stem_accent_style.over(base), buf);
            r = rows.left(r, " │ ", self.axis_style.over(base), buf);

            var leaves: [64]u8 = undefined;
            var l_len: usize = 0;
            outer: for (0..10) |d| {
                var c: u8 = 0;
                while (c < b.digit_counts[d]) : (c += 1) {
                    if (l_len + 2 > leaves.len) break :outer;
                    if (l_len > 0) {
                        leaves[l_len] = ' ';
                        l_len += 1;
                    }
                    leaves[l_len] = @intCast('0' + d);
                    l_len += 1;
                }
            }
            rows.cut(r, leaves[0..l_len], self.leaf_info_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stem leaf plot groups exact digits by stem with counts" {
    var sl: StemLeafPlot = .{
        .title = "Wait (s)",
        .stem_unit = 10,
        .values = &.{ 12, 15, 15, 21, 24, 28, 30, 33 },
    };
    try expectRender(
        testing.allocator,
        28,
        4,
        sl,
        \\Wait (s)         n=8 unit=10
        \\   1 │ 2 5 5             (3)
        \\   2 │ 1 4 8             (3)
        \\   3 │ 0 3               (2)
        ,
    );
    const area: Rect = .init(0, 0, 28, 4);
    try testing.expect(sl.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(usize, 1), sl.selected);
    try testing.expect(sl.handleMouse(.{ .col = 2, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(usize, 0), sl.selected);
    try expectRender(testing.allocator, 0, 0, sl, "");
    try expectRender(testing.allocator, 1, 1, StemLeafPlot{}, "N");
}
