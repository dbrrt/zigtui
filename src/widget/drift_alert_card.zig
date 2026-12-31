//! `DriftAlertCard`: embedding and topic distribution shift monitor flagging
//! elevated Population Stability Index (`PSI`) scores and unindexed query clusters.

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

pub const DriftCluster = struct {
    topic: []const u8,
    query_share_pct: f64 = 0.0,
    psi_score: f64 = 0.0,
    indexed: bool = true,
};

pub const DriftAlertCard = struct {
    title: []const u8 = "Embedding Drift Monitor",
    overall_psi: f64 = 0.0,
    threshold_psi: f64 = 0.20,
    clusters: []const DriftCluster = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No query clusters observed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stable_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    alert_danger_style: Style = Style.default.withFg(.red).withBold(),
    unindexed_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPsi(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 9.99) else 0.0;
    }

    fn cleanPct(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 100.0) else 0.0;
    }

    pub fn isDrifting(self: DriftAlertCard) bool {
        return cleanPsi(self.overall_psi) >= cleanPsi(self.threshold_psi);
    }

    pub fn unindexedCount(self: DriftAlertCard) usize {
        var count: usize = 0;
        for (self.clusters) |c| {
            if (!c.indexed) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *DriftAlertCard, key: Key) bool {
        const n = self.clusters.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DriftAlertCard, event: MouseEvent, area: Rect) bool {
        const n = self.clusters.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: DriftAlertCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.clusters.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const psi = cleanPsi(self.overall_psi);
        const thresh = @max(cleanPsi(self.threshold_psi), 0.01);
        const drifting = psi >= thresh;
        const ok_st = self.stable_success_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);
        const bad_st = self.alert_danger_style.over(self.style);
        const unidx_st = self.unindexed_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var pbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "PSI:{s} {s} ({d} gap)",
                .{
                    format.compact(psi, &pbuf),
                    if (drifting) "!DRIFT" else "STABLE",
                    self.unindexedCount(),
                },
                if (drifting) bad_st else ok_st,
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
            const cl = self.clusters[idx];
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
            const c_psi = cleanPsi(cl.psi_score);
            const c_pct = cleanPct(cl.query_share_pct);
            var sbuf: [16]u8 = undefined;
            var qbuf: [16]u8 = undefined;

            rem = rows.rightFmt(
                rem,
                4,
                "{s}",
                .{if (cl.indexed) "[INDEXED]  " else "[UNINDEXED]"},
                if (cl.indexed) meta else unidx_st,
                buf,
            );
            rem = rows.rightFmt(
                rem,
                4,
                "PSI {s} ",
                .{format.compact(c_psi, &sbuf)},
                if (c_psi >= thresh) bad_st else if (c_psi >= thresh * 0.6) warn_st else ok_st,
                buf,
            );
            rem = rows.rightFmt(
                rem,
                4,
                "{s}% ",
                .{format.compact(c_pct, &qbuf)},
                meta,
                buf,
            );

            rows.cut(
                rem,
                cl.topic,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "drift alert card detects psi threshold breach and counts unindexed clusters" {
    var dac: DriftAlertCard = .{
        .title = "Query Drift Monitor",
        .overall_psi = 0.27,
        .threshold_psi = 0.20,
        .clusters = &.{
            .{ .topic = "koji_fermentation", .query_share_pct = 24.5, .psi_score = 0.34, .indexed = false },
            .{ .topic = "induction_wok_heat", .query_share_pct = 18.0, .psi_score = 0.22, .indexed = false },
            .{ .topic = "classic_mother_sauces", .query_share_pct = 41.2, .psi_score = 0.06, .indexed = true },
        },
    };
    try testing.expect(dac.isDrifting());
    try testing.expectEqual(@as(usize, 2), dac.unindexedCount());
    try testing.expect(dac.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dac.selected);
    try testing.expect(dac.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), dac.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dac.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dac, "");
    try expectRender(testing.allocator, 1, 1, DriftAlertCard{}, "N");
}
