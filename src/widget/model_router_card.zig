//! `ModelRouterCard`: intent-based routing table showing classifier intent rule,
//! target tier model, eval win rate, and relative cost savings.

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

pub const RouterRule = struct {
    intent: []const u8,
    target_model: []const u8,
    win_rate_pct: f64 = 0.0,
    cost_saved_pct: f64 = 0.0,
    requests: u32 = 0,
};

pub const ModelRouterCard = struct {
    title: []const u8 = "Intent Model Router",
    rules: []const RouterRule = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No model routing rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    model_info_style: Style = Style.default.withFg(.cyan).withBold(),
    saved_success_style: Style = Style.default.withFg(.green).withBold(),
    win_accent_style: Style = Style.default.withFg(.magenta),
    low_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPct(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 100.0) else 0.0;
    }

    pub fn totalRequests(self: ModelRouterCard) u64 {
        var sum: u64 = 0;
        for (self.rules) |r| sum += r.requests;
        return sum;
    }

    pub fn meanSavedPct(self: ModelRouterCard) f64 {
        if (self.rules.len == 0) return 0.0;
        var sum: f64 = 0.0;
        for (self.rules) |r| sum += cleanPct(r.cost_saved_pct);
        return sum / @as(f64, @floatFromInt(self.rules.len));
    }

    pub fn handleKey(self: *ModelRouterCard, key: Key) bool {
        const n = self.rules.len;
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

    pub fn handleMouse(self: *ModelRouterCard, event: MouseEvent, area: Rect) bool {
        const n = self.rules.len;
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

    pub fn render(self: ModelRouterCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.rules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const mdl_st = self.model_info_style.over(self.style);
        const sav_st = self.saved_success_style.over(self.style);
        const win_st = self.win_accent_style.over(self.style);
        const warn_st = self.low_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var sbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} reqs -{s}% cost",
                .{ self.totalRequests(), format.compact(self.meanSavedPct(), &sbuf) },
                sav_st,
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
            const rl = self.rules[idx];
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
            const win = cleanPct(rl.win_rate_pct);
            const sav = cleanPct(rl.cost_saved_pct);
            var wbuf: [16]u8 = undefined;
            var cbuf: [16]u8 = undefined;

            rem = rows.rightFmt(rem, 4, " -{s}%", .{format.compact(sav, &cbuf)}, sav_st, buf);
            rem = rows.rightFmt(
                rem,
                4,
                " win:{s}%",
                .{format.compact(win, &wbuf)},
                if (win < 80.0) warn_st else win_st,
                buf,
            );
            rem = rows.rightFmt(rem, 4, " -> {s}", .{rl.target_model}, mdl_st, buf);

            rows.cut(
                rem,
                rl.intent,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "model router card aggregates routed requests and average cost savings" {
    var mrc: ModelRouterCard = .{
        .title = "Model Router",
        .rules = &.{
            .{ .intent = "unit_conversion", .target_model = "haiku-4-5", .win_rate_pct = 98.2, .cost_saved_pct = 86.0, .requests = 1420 },
            .{ .intent = "wine_pairing", .target_model = "sonnet-4-5", .win_rate_pct = 93.5, .cost_saved_pct = 54.0, .requests = 680 },
            .{ .intent = "menu_costing_audit", .target_model = "opus-4", .win_rate_pct = 96.8, .cost_saved_pct = 10.0, .requests = 210 },
        },
    };
    try testing.expectEqual(@as(u64, 2310), mrc.totalRequests());
    try testing.expect(mrc.meanSavedPct() > 45.0);
    try testing.expect(mrc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mrc.selected);
    try testing.expect(mrc.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), mrc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mrc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mrc, "");
    try expectRender(testing.allocator, 1, 1, ModelRouterCard{}, "N");
}
