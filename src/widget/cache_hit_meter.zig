//! `CacheHitMeter`: prompt-cache prefix reuse meter comparing cached hits,
//! newly written cache tokens, and uncached input tokens.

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

pub const CacheHitMeter = struct {
    title: []const u8 = "Prompt Cache",
    cached_tokens: u32 = 0,
    write_tokens: u32 = 0,
    uncached_tokens: u32 = 0,
    ttl_seconds: u32 = 300,
    saved_usd: f64 = 0,
    selected_tier: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    write_accent_style: Style = Style.default.withFg(.cyan),
    miss_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalTokens(self: CacheHitMeter) u64 {
        return @as(u64, self.cached_tokens) + @as(u64, self.write_tokens) + @as(u64, self.uncached_tokens);
    }

    pub fn hitRate(self: CacheHitMeter) f64 {
        const tot = self.totalTokens();
        if (tot == 0) return 0;
        return @as(f64, @floatFromInt(self.cached_tokens)) / @as(f64, @floatFromInt(tot));
    }

    fn cleanSaved(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1e6) else 0;
    }

    pub fn handleKey(self: *CacheHitMeter, key: Key) bool {
        if (!self.focused) return false;
        const cur: usize = @min(self.selected_tier, 2);
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected_tier = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected_tier = @min(cur + 1, 2);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CacheHitMeter, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected_tier, 2);
        if (event.action == .scroll_up) {
            self.selected_tier = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_tier = @min(cur + 1, 2);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            if (event.row == body.y and body.width > 0) {
                self.selected_tier = @min((@as(usize, event.col - body.x) * 3) / @as(usize, body.width), 2);
                return true;
            }
            const list_area = rows.below(body, 1);
            if (list_area.contains(event.position())) {
                self.selected_tier = @min(@as(usize, event.row - list_area.y), 2);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: CacheHitMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const tot = self.totalTokens();
        const denom: u64 = @max(@as(u64, 1), tot);
        const hr_pct: u64 = (@as(u64, self.cached_tokens) * 100) / denom;
        const sel: usize = @min(self.selected_tier, 2);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var sbuf: [16]u8 = undefined;
            const hdr_st = if (hr_pct >= 60)
                self.hit_success_style.over(self.style)
            else if (hr_pct >= 25)
                self.write_accent_style.over(self.style)
            else
                self.miss_warning_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, " ttl:{d}s", .{self.ttl_seconds}, meta, buf);
            hdr = rows.rightFmt(
                hdr,
                6,
                "hit {d}% -${s}",
                .{ hr_pct, format.compact(cleanSaved(self.saved_usd), &sbuf) },
                hdr_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Stacked reuse bar: `█` cached, `▒` write, `░` uncached.
        const trk_st = self.track_style.over(self.style);
        var col: u16 = 0;
        while (col < body.width) : (col += 1) {
            _ = buf.setCell(body.x + col, body.y, "░", trk_st);
        }

        const tier_tokens = [3]u32{ self.cached_tokens, self.write_tokens, self.uncached_tokens };
        const tier_glyphs = [3][]const u8{ "█", "▒", "░" };
        const tier_labels = [3][]const u8{ "Cached Hit", "Cache Write", "Uncached" };
        const tier_styles = [3]Style{
            self.hit_success_style.over(self.style),
            self.write_accent_style.over(self.style),
            self.miss_warning_style.over(self.style),
        };

        if (tot > 0) {
            var cx: u16 = 0;
            var t: usize = 0;
            while (t < 3) : (t += 1) {
                if (tier_tokens[t] == 0 or cx >= body.width) continue;
                const raw_w: u64 = (@as(u64, tier_tokens[t]) * @as(u64, body.width) + denom / 2) / denom;
                const w: u16 = @intCast(@min(@as(u64, body.width - cx), @max(@as(u64, 1), raw_w)));
                var c: u16 = 0;
                while (c < w and cx + c < body.width) : (c += 1) {
                    _ = buf.setCell(body.x + cx + c, body.y, tier_glyphs[t], tier_styles[t]);
                }
                cx += w;
            }
        } else if (self.focused and body.width > 0) {
            _ = buf.setCell(body.x, body.y, "◆", self.selected_style.over(self.style));
        }

        const list_area = rows.below(body, 1);
        if (list_area.isEmpty()) return;

        var r: u16 = 0;
        while (r < list_area.height and r < 3) : (r += 1) {
            const is_sel = (r == sel) and self.focused;
            const y = list_area.y + r;
            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 1) continue;
            _ = buf.setCell(list_area.x + 1, y, tier_glyphs[r], tier_styles[r]);
            if (list_area.width <= 3) continue;

            var rem: Rect = .init(list_area.x + 3, y, list_area.width - 3, 1);
            const t_pct: u64 = if (tot > 0) (@as(u64, tier_tokens[r]) * 100) / denom else 0;
            rem = rows.rightFmt(rem, 6, "{d} tok ({d}%)", .{ tier_tokens[r], t_pct }, tier_styles[r], buf);
            rows.cut(
                rem,
                tier_labels[r],
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cache hit meter computes prefix hit rate and navigates tiers" {
    var chm: CacheHitMeter = .{
        .title = "Recipe Prefix Cache",
        .cached_tokens = 18_400,
        .write_tokens = 2_600,
        .uncached_tokens = 3_000,
        .ttl_seconds = 300,
        .saved_usd = 0.42,
    };
    try testing.expectEqual(@as(u64, 24_000), chm.totalTokens());
    try testing.expect(chm.hitRate() > 0.75);
    try testing.expect(chm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), chm.selected_tier);
    try testing.expect(chm.handleMouse(.{ .col = 8, .row = 4, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    try testing.expectEqual(@as(usize, 2), chm.selected_tier);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    chm.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, chm, "");
    try expectRender(testing.allocator, 1, 1, CacheHitMeter{}, "◆");
}
