//! `LatencyHistogram`: TTFT and end-to-end turn latency distribution comparing
//! `p50`, `p95`, and `p99` percentiles across candidate models.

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

pub const ModelLatencyRow = struct {
    model: []const u8,
    ttft_ms: u32 = 0,
    p50_ms: u32,
    p95_ms: u32,
    p99_ms: u32,
};

pub const LatencyHistogram = struct {
    title: []const u8 = "Turn Latency Distribution",
    models: []const ModelLatencyRow = &.{},
    selected: usize = 0,
    show_ttft: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No model latency profiles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ttft_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    p50_success_style: Style = Style.default.withFg(.green),
    p95_warning_style: Style = Style.default.withFg(.yellow),
    p99_danger_style: Style = Style.default.withFg(.red),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn maxP99(self: LatencyHistogram) u32 {
        var mx: u32 = 1;
        for (self.models) |m| {
            mx = @max(mx, @max(m.p99_ms, @max(m.p95_ms, @max(m.p50_ms, m.ttft_ms))));
        }
        return mx;
    }

    pub fn fastestModel(self: LatencyHistogram) ?[]const u8 {
        if (self.models.len == 0) return null;
        var best = self.models[0];
        for (self.models[1..]) |m| {
            if (m.p50_ms < best.p50_ms) best = m;
        }
        return best.model;
    }

    pub fn handleKey(self: *LatencyHistogram, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_ttft = !self.show_ttft;
            return true;
        }
        const n = self.models.len;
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
        return false;
    }

    pub fn handleMouse(self: *LatencyHistogram, event: MouseEvent, area: Rect) bool {
        const n = self.models.len;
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

    pub fn render(self: LatencyHistogram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.models.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ttft_st = self.ttft_accent_style.over(self.style);
        const p50_st = self.p50_success_style.over(self.style);
        const p95_st = self.p95_warning_style.over(self.style);
        const p99_st = self.p99_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_ttft) {
                hdr = rows.rightFmt(hdr, 6, "▪TTFT █p50 ▓p95 ▒p99", .{}, meta, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "█p50 ▓p95 ▒p99", .{}, meta, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const scale_max: f64 = @floatFromInt(self.maxP99());

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const m = self.models[idx];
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
            if (self.show_ttft) {
                rem = rows.rightFmt(rem, 4, " {d}/{d}/{d}ms", .{ m.ttft_ms, m.p50_ms, m.p99_ms }, meta, buf);
            } else {
                rem = rows.rightFmt(rem, 4, " {d}/{d}/{d}ms", .{ m.p50_ms, m.p95_ms, m.p99_ms }, meta, buf);
            }

            const name_w: u16 = @min(rem.width, 13);
            rows.cut(
                .init(rem.x, y, name_w, 1),
                m.model,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width > name_w + 3) {
                const bx = rem.x + name_w + 1;
                const bw = rem.width - name_w - 1;
                const bw_f: f64 = @floatFromInt(bw);
                const c_ttft: u16 = if (self.show_ttft)
                    @min(bw, @as(u16, @intFromFloat(@round((@as(f64, @floatFromInt(m.ttft_ms)) / scale_max) * bw_f))))
                else
                    0;
                const c_p50: u16 = @min(bw, @as(u16, @intFromFloat(@round((@as(f64, @floatFromInt(m.p50_ms)) / scale_max) * bw_f))));
                const c_p95: u16 = @min(bw, @as(u16, @intFromFloat(@round((@as(f64, @floatFromInt(m.p95_ms)) / scale_max) * bw_f))));
                const c_p99: u16 = @min(bw, @as(u16, @intFromFloat(@round((@as(f64, @floatFromInt(m.p99_ms)) / scale_max) * bw_f))));

                var c: u16 = 0;
                while (c < bw) : (c += 1) {
                    if (c < c_ttft) {
                        _ = buf.setCell(bx + c, y, "▪", ttft_st);
                    } else if (c < c_p50) {
                        _ = buf.setCell(bx + c, y, "█", p50_st);
                    } else if (c < c_p95) {
                        _ = buf.setCell(bx + c, y, "▓", p95_st);
                    } else if (c < c_p99) {
                        _ = buf.setCell(bx + c, y, "▒", p99_st);
                    } else {
                        _ = buf.setCell(bx + c, y, "░", trk_st);
                    }
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "latency histogram identifies fastest p50 model and toggles ttft segment" {
    var lh: LatencyHistogram = .{
        .title = "Latency Histogram",
        .models = &.{
            .{ .model = "haiku-4-5", .ttft_ms = 120, .p50_ms = 340, .p95_ms = 610, .p99_ms = 890 },
            .{ .model = "sonnet-4-5", .ttft_ms = 240, .p50_ms = 680, .p95_ms = 1240, .p99_ms = 1720 },
            .{ .model = "opus-4", .ttft_ms = 410, .p50_ms = 1150, .p95_ms = 2090, .p99_ms = 2850 },
        },
    };
    try testing.expectEqualStrings("haiku-4-5", lh.fastestModel().?);
    try testing.expectEqual(@as(u32, 2850), lh.maxP99());
    try testing.expect(lh.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lh.selected);
    try testing.expect(lh.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!lh.show_ttft);
    try testing.expect(lh.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), lh.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lh.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lh, "");
    try expectRender(testing.allocator, 1, 1, LatencyHistogram{}, "N");
}
