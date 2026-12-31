//! `QuantizationTable`: precision comparison grid (`BF16`, `FP16`, `Q8_0`,
//! `Q4_K_M`) trading off VRAM footprint, generation tok/s, and perplexity.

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

pub const QuantVariant = struct {
    format_name: []const u8,
    bits_per_weight: f64 = 16.0,
    vram_gb: f64 = 0.0,
    tok_per_sec: f64 = 0.0,
    perplexity: f64 = 0.0,
    recommended: bool = false,
};

pub const QuantizationTable = struct {
    title: []const u8 = "Quantization Tradeoffs",
    variants: []const QuantVariant = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No quantization variants",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    rec_success_style: Style = Style.default.withFg(.green).withBold(),
    speed_info_style: Style = Style.default.withFg(.cyan),
    vram_accent_style: Style = Style.default.withFg(.magenta),
    ppl_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPos(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 99_999.0) else 0.0;
    }

    pub fn fastestIndex(self: QuantizationTable) ?usize {
        if (self.variants.len == 0) return null;
        var best_i: usize = 0;
        var best_s: f64 = cleanPos(self.variants[0].tok_per_sec);
        for (self.variants[1..], 1..) |v, idx| {
            const s = cleanPos(v.tok_per_sec);
            if (s > best_s) {
                best_s = s;
                best_i = idx;
            }
        }
        return best_i;
    }

    pub fn handleKey(self: *QuantizationTable, key: Key) bool {
        const n = self.variants.len;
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

    pub fn handleMouse(self: *QuantizationTable, event: MouseEvent, area: Rect) bool {
        const n = self.variants.len;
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

    pub fn render(self: QuantizationTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.variants.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rec_st = self.rec_success_style.over(self.style);
        const spd_st = self.speed_info_style.over(self.style);
        const vrm_st = self.vram_accent_style.over(self.style);
        const ppl_st = self.ppl_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "bpw  VRAM   tok/s   PPL", .{}, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const qv = self.variants[idx];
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
            var pbuf: [16]u8 = undefined;
            var tbuf: [16]u8 = undefined;
            var vbuf: [16]u8 = undefined;
            var bbuf: [16]u8 = undefined;

            rem = rows.rightFmt(rem, 4, " {s:>5}", .{format.compact(cleanPos(qv.perplexity), &pbuf)}, ppl_st, buf);
            rem = rows.rightFmt(rem, 4, " {s:>5}/s", .{format.compact(cleanPos(qv.tok_per_sec), &tbuf)}, spd_st, buf);
            rem = rows.rightFmt(rem, 4, " {s:>4}G", .{format.compact(cleanPos(qv.vram_gb), &vbuf)}, vrm_st, buf);
            rem = rows.rightFmt(rem, 4, " {s:>4}b", .{format.compact(cleanPos(qv.bits_per_weight), &bbuf)}, meta, buf);

            if (qv.recommended) {
                rem = rows.left(rem, "✓ ", rec_st, buf);
            } else {
                rem = rows.left(rem, "  ", meta, buf);
            }

            rows.cut(
                rem,
                qv.format_name,
                if (is_sel) self.selected_style.over(self.style) else if (qv.recommended) rec_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "quantization table identifies highest throughput variant and navigates rows" {
    var qt: QuantizationTable = .{
        .title = "Quantization Grid",
        .variants = &.{
            .{ .format_name = "BF16", .bits_per_weight = 16.0, .vram_gb = 16.4, .tok_per_sec = 42.0, .perplexity = 5.41 },
            .{ .format_name = "Q8_0", .bits_per_weight = 8.5, .vram_gb = 8.9, .tok_per_sec = 74.5, .perplexity = 5.43 },
            .{ .format_name = "Q4_K_M", .bits_per_weight = 4.8, .vram_gb = 5.2, .tok_per_sec = 118.0, .perplexity = 5.56, .recommended = true },
        },
    };
    try testing.expectEqual(@as(?usize, 2), qt.fastestIndex());
    try testing.expect(qt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), qt.selected);
    try testing.expect(qt.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), qt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    qt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, qt, "");
    try expectRender(testing.allocator, 1, 1, QuantizationTable{}, "N");
}
