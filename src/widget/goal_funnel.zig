//! `GoalFunnel`: stepwise conversion funnel bars showing top-of-funnel share,
//! stage-to-stage drop-off rates, and comparison segment conversion deltas.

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

pub const GoalFunnelStep = struct {
    name: []const u8,
    primary_count: f64,
    compare_count: f64 = 0,
};

pub const GoalFunnel = struct {
    title: []const u8 = "Goal Funnel",
    primary_label: []const u8 = "Curr",
    compare_label: []const u8 = "Prev",
    steps: []const GoalFunnelStep = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No funnel steps",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    compare_info_style: Style = Style.default.withFg(.magenta),
    gain_success_style: Style = Style.default.withFg(.green),
    drop_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) @max(0.0, std.math.clamp(v, 0, 1e12)) else 0;
    }

    pub fn primarySharePct(self: GoalFunnel, idx: usize) f64 {
        if (self.steps.len == 0 or idx >= self.steps.len) return 0;
        const top = clean(self.steps[0].primary_count);
        if (top <= 1e-9) return 0;
        return std.math.clamp((clean(self.steps[idx].primary_count) / top) * 100.0, 0, 100);
    }

    pub fn compareSharePct(self: GoalFunnel, idx: usize) f64 {
        if (self.steps.len == 0 or idx >= self.steps.len) return 0;
        const top = clean(self.steps[0].compare_count);
        if (top <= 1e-9) return 0;
        return std.math.clamp((clean(self.steps[idx].compare_count) / top) * 100.0, 0, 100);
    }

    pub fn stepDropPct(self: GoalFunnel, idx: usize) f64 {
        if (idx == 0 or idx >= self.steps.len) return 0;
        const prev = clean(self.steps[idx - 1].primary_count);
        const cur = clean(self.steps[idx].primary_count);
        if (prev <= 1e-9 or cur >= prev) return 0;
        return ((prev - cur) / prev) * 100.0;
    }

    pub fn handleKey(self: *GoalFunnel, key: Key) bool {
        const n = self.steps.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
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

    pub fn handleMouse(self: *GoalFunnel, event: MouseEvent, area: Rect) bool {
        const n = self.steps.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected, n - 1);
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

    pub fn render(self: GoalFunnel, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.steps.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        const has_cmp = clean(self.steps[0].compare_count) > 0;
        const e2e = self.primarySharePct(n - 1);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var ebuf: [20]u8 = undefined;
            var dbuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            const drop = self.stepDropPct(sel);
            hdr = rows.rightFmt(
                hdr,
                6,
                "E2E {s}% drop:-{s}%",
                .{ format.compact(e2e, &ebuf), format.compact(drop, &dbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const prim_st = self.primary_accent_style.over(self.style);
        const cmp_st = self.compare_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const st = self.steps[idx];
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
            const p_share = self.primarySharePct(idx);
            const c_share = self.compareSharePct(idx);
            const drop = self.stepDropPct(idx);

            var sbuf: [20]u8 = undefined;
            var dbuf: [20]u8 = undefined;
            if (has_cmp) {
                const delta = p_share - c_share;
                const d_st = if (delta >= 0)
                    self.gain_success_style.over(self.style)
                else
                    self.drop_warning_style.over(self.style);
                const arrow: []const u8 = if (delta >= 0) "▲+" else "▼";
                rem = rows.rightFmt(
                    rem,
                    4,
                    "{s}% {s}{s}%",
                    .{ format.compact(p_share, &sbuf), arrow, format.compact(delta, &dbuf) },
                    d_st,
                    buf,
                );
            } else {
                rem = rows.rightFmt(
                    rem,
                    4,
                    "{s}% (-{s}%)",
                    .{ format.compact(p_share, &sbuf), format.compact(drop, &dbuf) },
                    if (drop > 30) self.drop_warning_style.over(self.style) else meta,
                    buf,
                );
            }

            if (rem.width >= 16) {
                const bw: u16 = @min(@as(u16, 14), rem.width / 2);
                const bx = rem.x + rem.width - bw;
                const fill_n: u16 = @intFromFloat(@round((p_share / 100.0) * @as(f64, @floatFromInt(bw))));
                const cmp_col: ?u16 = if (has_cmp and bw > 1)
                    @as(u16, @intFromFloat(@round((c_share / 100.0) * @as(f64, @floatFromInt(bw - 1)))))
                else
                    null;

                var c: u16 = 0;
                while (c < bw) : (c += 1) {
                    if (cmp_col != null and c == cmp_col.?) {
                        _ = buf.setCell(bx + c, y, "│", cmp_st);
                    } else if (c < fill_n) {
                        _ = buf.setCell(bx + c, y, "█", prim_st);
                    } else {
                        _ = buf.setCell(bx + c, y, "░", trk_st);
                    }
                }
                rem.width -= bw + 1;
            }

            const lbl_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            rows.cut(rem, st.name, lbl_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "goal funnel renders conversion steps dropoff and comparison delta" {
    var gf: GoalFunnel = .{
        .title = "Reservation Funnel",
        .steps = &.{
            .{ .name = "Menu View", .primary_count = 2000, .compare_count = 1900 },
            .{ .name = "Pick Table", .primary_count = 1160, .compare_count = 1020 },
            .{ .name = "Guest Info", .primary_count = 740, .compare_count = 640 },
            .{ .name = "Booked", .primary_count = 520, .compare_count = 418 },
        },
    };
    try testing.expectApproxEqAbs(@as(f64, 26.0), gf.primarySharePct(3), 0.01);
    try testing.expect(gf.stepDropPct(1) > 40.0);
    try testing.expect(gf.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), gf.selected);
    try testing.expect(gf.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    gf.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, gf, "");
    try expectRender(testing.allocator, 1, 1, GoalFunnel{}, "N");
}
