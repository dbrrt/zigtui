//! `PsiPressureMeters`: Linux Pressure Stall Information (`/proc/pressure/*`)
//! displaying `CPU`, `memory`, and `I/O` `some`/`full` `10s`/`60s`/`300s` stall `%`.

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

pub const PsiResourceRow = struct {
    resource_name: []const u8,
    some_avg10_pct: f32 = 0.0,
    some_avg60_pct: f32 = 0.0,
    full_avg10_pct: f32 = 0.0,
    total_stall_ms: u64 = 0,
};

pub const PsiPressureMeters = struct {
    title: []const u8 = "Linux PSI (/proc/pressure)",
    resources: []const PsiResourceRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_avg60: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No PSI stall metrics available",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    calm_success_style: Style = Style.default.withFg(.green),
    elevated_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stalled_danger_style: Style = Style.default.withFg(.red).withBold(),
    avg_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPct(val: f32) f32 {
        if (!std.math.isFinite(val)) return 0.0;
        return std.math.clamp(val, 0.0, 100.0);
    }

    pub fn pressuredCount(self: PsiPressureMeters) usize {
        var count: usize = 0;
        for (self.resources) |rs| {
            if (cleanPct(rs.some_avg10_pct) >= 10.0 or cleanPct(rs.full_avg10_pct) >= 5.0) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *PsiPressureMeters) ?usize {
        const req = self.inspect_requested;
        self.inspect_requested = null;
        return req;
    }

    pub fn handleKey(self: *PsiPressureMeters, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('6', .{}) or key.matches('a', .{})) {
            self.show_avg60 = !self.show_avg60;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.resources.len;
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
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PsiPressureMeters, event: MouseEvent, area: Rect) bool {
        const n = self.resources.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PsiPressureMeters, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.resources.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.calm_success_style.over(self.style);
        const wrn_st = self.elevated_warning_style.over(self.style);
        const bad_st = self.stalled_danger_style.over(self.style);
        const avg_st = self.avg_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const hot = self.pressuredCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} stalled",
                .{ hot, n },
                if (hot > 0) bad_st else ok_st,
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
            const rs = self.resources[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s10 = cleanPct(rs.some_avg10_pct);
            const s60 = cleanPct(rs.some_avg60_pct);
            const f10 = cleanPct(rs.full_avg10_pct);
            const row_st = if (f10 >= 10.0 or s10 >= 25.0)
                bad_st
            else if (f10 >= 3.0 or s10 >= 8.0)
                wrn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " s:{d:.1}% f:{d:.1}%", .{ s10, f10 }, row_st, buf);

            if (self.show_avg60) {
                rem = rows.rightFmt(rem, 6, " 60s:{d:.1}% ", .{s60}, avg_st, buf);
            }

            if (self.show_bars and rem.width > 14) {
                const bw: u16 = 6;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const scaled: f32 = @min(100.0, s10 * 2.0);
                const filled: u16 = @intFromFloat((scaled * @as(f32, @floatFromInt(bw))) / 100.0 + 0.5);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) row_st else trk_st,
                    );
                }
            }

            rows.cut(
                rem,
                rs.resource_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "psi pressure meters counts stalled resources and toggles avg60 and bars" {
    var psi: PsiPressureMeters = .{
        .resources = &.{
            .{ .resource_name = "cpu", .some_avg10_pct = 2.4, .some_avg60_pct = 1.9, .full_avg10_pct = 0.0, .total_stall_ms = 840 },
            .{ .resource_name = "io", .some_avg10_pct = 28.5, .some_avg60_pct = 19.2, .full_avg10_pct = 12.1, .total_stall_ms = 49200 },
        },
    };
    try testing.expectEqual(@as(usize, 1), psi.pressuredCount());
    try testing.expect(psi.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), psi.selected);
    try testing.expect(psi.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), psi.takeInspect());
    try testing.expect(psi.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!psi.show_avg60);
    try testing.expect(psi.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!psi.show_bars);
    try testing.expect(psi.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), psi.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    psi.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, psi, "");
    try expectRender(testing.allocator, 1, 1, PsiPressureMeters{}, "N");
}
