//! `CacheTierMeter`: multi-tier `L1 RAM` / `L2 NVMe` / `L3 Object` read-hit
//! waterfall showing hit share `%`, p95 latency, and origin-miss spillover.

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

pub const CacheTierRow = struct {
    tier_name: []const u8,
    served_pct: u8 = 50,
    p95_latency_label: []const u8 = "0.3ms",
    capacity_label: []const u8 = "32GB",
    is_origin_miss: bool = false,
};

pub const CacheTierMeter = struct {
    title: []const u8 = "Cache Waterfall: recipe-blobs",
    total_reads_per_sec: u32 = 64_200,
    tiers: []const CacheTierRow = &.{},
    selected: usize = 0,
    warm_requested: ?usize = null,
    show_latency: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cache tiers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    l1_success_style: Style = Style.default.withFg(.green).withBold(),
    tier_info_style: Style = Style.default.withFg(.cyan),
    origin_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cachedHitPct(self: CacheTierMeter) u8 {
        var sum: u8 = 0;
        for (self.tiers) |tr| {
            if (!tr.is_origin_miss) sum +|= tr.served_pct;
        }
        return @min(sum, 100);
    }

    pub fn takeWarm(self: *CacheTierMeter) ?usize {
        const w = self.warm_requested;
        self.warm_requested = null;
        return w;
    }

    pub fn handleKey(self: *CacheTierMeter, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_latency = !self.show_latency;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.tiers.len;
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
            self.warm_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CacheTierMeter, event: MouseEvent, area: Rect) bool {
        const n = self.tiers.len;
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
            if (next == cur) self.warm_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CacheTierMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tiers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const l1_st = self.l1_success_style.over(self.style);
        const tir_st = self.tier_info_style.over(self.style);
        const org_st = self.origin_warning_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}% hit · {d}/s",
                .{ self.cachedHitPct(), self.total_reads_per_sec },
                l1_st,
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
            const tr = self.tiers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = std.math.clamp(tr.served_pct, 0, 100);
            const row_st = if (tr.is_origin_miss)
                org_st
            else if (idx == 0)
                l1_st
            else
                tir_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, row_st, buf);
            if (self.show_latency) {
                rem = rows.rightFmt(rem, 6, " p95:{s}", .{tr.p95_latency_label}, meta, buf);
            }
            if (self.show_bars and rem.width >= 16) {
                const filled: usize = (@as(usize, pct) * 8 + 50) / 100;
                var bbuf: [32]u8 = undefined;
                var pos: usize = 0;
                bbuf[pos] = ' ';
                pos += 1;
                var bi: usize = 0;
                while (bi < 8) : (bi += 1) {
                    const g = if (bi < filled) "█" else "░";
                    @memcpy(bbuf[pos .. pos + g.len], g);
                    pos += g.len;
                }
                rem = rows.right(rem, bbuf[0..pos], 8, if (filled > 0) row_st else trk_st, buf);
            }

            rem = rows.left(
                rem,
                if (tr.is_origin_miss) "[~MISS] " else "[●HIT]  ",
                row_st,
                buf,
            );
            var tbuf: [48]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "{s} ({s})", .{ tr.tier_name, tr.capacity_label }) catch tr.tier_name;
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

test "cache tier meter computes aggregate cache hit ratio and toggles bars" {
    var ct: CacheTierMeter = .{
        .tiers = &.{
            .{ .tier_name = "L1 DRAM", .served_pct = 74, .p95_latency_label = "0.2ms", .capacity_label = "16GB" },
            .{ .tier_name = "L2 NVMe", .served_pct = 21, .p95_latency_label = "1.4ms", .capacity_label = "512GB" },
            .{ .tier_name = "L3 S3 Origin", .served_pct = 5, .p95_latency_label = "38ms", .capacity_label = "bucket", .is_origin_miss = true },
        },
    };
    try testing.expectEqual(@as(u8, 95), ct.cachedHitPct());
    try testing.expect(ct.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ct.selected);
    try testing.expect(ct.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ct.takeWarm());
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!ct.show_latency);
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!ct.show_bars);
    try testing.expect(ct.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ct.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ct.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ct, "");
    try expectRender(testing.allocator, 1, 1, CacheTierMeter{}, "N");
}
