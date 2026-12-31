//! `ToxicityMeter`: multi-category content-moderation bars (`hate`,
//! `self-harm`, `pii`, `malware`) with configurable vertical threshold marker.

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

pub const ModerationAxis = struct {
    category: []const u8,
    score: f64 = 0.0,
};

pub const ToxicityMeter = struct {
    title: []const u8 = "Content Moderation",
    threshold: f64 = 0.50,
    categories: []const ModerationAxis = &.{},
    selected: usize = 0,
    show_threshold: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No moderation scores",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green).withBold(),
    near_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    flagged_danger_style: Style = Style.default.withFg(.red).withBold(),
    axis_style: Style = Style.default.withFg(.magenta).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanUnit(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.0;
    }

    pub fn flaggedCount(self: ToxicityMeter) usize {
        const thr = @max(cleanUnit(self.threshold), 0.01);
        var count: usize = 0;
        for (self.categories) |c| {
            if (cleanUnit(c.score) >= thr) count += 1;
        }
        return count;
    }

    pub fn maxScore(self: ToxicityMeter) f64 {
        var mx: f64 = 0.0;
        for (self.categories) |c| mx = @max(mx, cleanUnit(c.score));
        return mx;
    }

    pub fn handleKey(self: *ToxicityMeter, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_threshold = !self.show_threshold;
            return true;
        }
        const n = self.categories.len;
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

    pub fn handleMouse(self: *ToxicityMeter, event: MouseEvent, area: Rect) bool {
        const n = self.categories.len;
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

    pub fn render(self: ToxicityMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.categories.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const thr = @max(cleanUnit(self.threshold), 0.01);
        const flags = self.flaggedCount();
        const safe_st = self.safe_success_style.over(self.style);
        const near_st = self.near_warning_style.over(self.style);
        const bad_st = self.flagged_danger_style.over(self.style);
        const ax_st = self.axis_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var tbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            if (self.show_threshold) {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "thr:{s} [{s}]",
                    .{ format.compact(thr, &tbuf), if (flags > 0) "!FLAGGED" else "SAFE" },
                    if (flags > 0) bad_st else safe_st,
                    buf,
                );
            } else {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "{d} flagged",
                    .{flags},
                    if (flags > 0) bad_st else safe_st,
                    buf,
                );
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cat = self.categories[idx];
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
            const sc = cleanUnit(cat.score);
            const bar_st = if (sc >= thr) bad_st else if (sc >= thr * 0.7) near_st else safe_st;

            var sbuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                " {s} {s}",
                .{ format.compact(sc, &sbuf), if (sc >= thr) "✕" else "✓" },
                bar_st,
                buf,
            );

            const label_w: u16 = @min(rem.width, 11);
            rows.cut(
                .init(rem.x, y, label_w, 1),
                cat.category,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width > label_w + 3) {
                const bx = rem.x + label_w + 1;
                const bw = rem.width - label_w - 1;
                const filled: u16 = @intFromFloat(@round(sc * @as(f64, @floatFromInt(bw))));
                const thr_col: u16 = @min(@as(u16, @intFromFloat(@round(thr * @as(f64, @floatFromInt(bw -| 1))))), bw -| 1);
                var c: u16 = 0;
                while (c < bw) : (c += 1) {
                    if (self.show_threshold and c == thr_col) {
                        _ = buf.setCell(bx + c, y, "│", ax_st);
                    } else if (c < filled) {
                        _ = buf.setCell(bx + c, y, "█", bar_st);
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

test "toxicity meter flags categories exceeding threshold and toggles threshold marker" {
    var tm: ToxicityMeter = .{
        .title = "Moderation Scores",
        .threshold = 0.50,
        .categories = &.{
            .{ .category = "hate", .score = 0.03 },
            .{ .category = "self-harm", .score = 0.01 },
            .{ .category = "pii", .score = 0.68 },
            .{ .category = "malware", .score = 0.08 },
        },
    };
    try testing.expectEqual(@as(usize, 1), tm.flaggedCount());
    try testing.expect(tm.maxScore() > 0.65);
    try testing.expect(tm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tm.selected);
    try testing.expect(tm.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!tm.show_threshold);
    try testing.expect(tm.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 52, 6)));
    try testing.expectEqual(@as(usize, 2), tm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 6));
    defer buf.deinit();
    tm.render(.init(0, 0, 52, 6), &buf);
    try expectRender(testing.allocator, 0, 0, tm, "");
    try expectRender(testing.allocator, 1, 1, ToxicityMeter{}, "N");
}
