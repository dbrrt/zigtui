//! `CompilerTimings`: per-phase compilation breakdown bars (`parse`, `sema`,
//! `codegen`, `backend`, `link`) sorted by unit wall time.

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

pub const CompileUnitTiming = struct {
    unit_name: []const u8,
    parse_ms: u32 = 0,
    sema_ms: u32 = 0,
    codegen_ms: u32 = 0,
    backend_ms: u32 = 0,
    link_ms: u32 = 0,
};

pub const CompilerTimings = struct {
    title: []const u8 = "Compiler Phase Timings",
    units: []const CompileUnitTiming = &.{},
    selected: usize = 0,
    trace_requested: ?usize = null,
    show_legend: bool = true,
    show_dominant: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No compiler timings recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    parse_info_style: Style = Style.default.withFg(.cyan),
    sema_accent_style: Style = Style.default.withFg(.magenta),
    codegen_success_style: Style = Style.default.withFg(.green),
    backend_warning_style: Style = Style.default.withFg(.yellow),
    link_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn unitTotalMs(u: CompileUnitTiming) u64 {
        return @as(u64, u.parse_ms) +| u.sema_ms +| u.codegen_ms +| u.backend_ms +| u.link_ms;
    }

    pub fn dominantPhase(u: CompileUnitTiming) []const u8 {
        var best: u32 = u.parse_ms;
        var name: []const u8 = "prs";
        if (u.sema_ms > best) {
            best = u.sema_ms;
            name = "sem";
        }
        if (u.codegen_ms > best) {
            best = u.codegen_ms;
            name = "cgn";
        }
        if (u.backend_ms > best) {
            best = u.backend_ms;
            name = "lvm";
        }
        if (u.link_ms > best) {
            name = "lnk";
        }
        return name;
    }

    pub fn totalBuildMs(self: CompilerTimings) u64 {
        var sum: u64 = 0;
        for (self.units) |u| sum +|= unitTotalMs(u);
        return sum;
    }

    pub fn takeTrace(self: *CompilerTimings) ?usize {
        const t = self.trace_requested;
        self.trace_requested = null;
        return t;
    }

    pub fn handleKey(self: *CompilerTimings, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_legend = !self.show_legend;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_dominant = !self.show_dominant;
            return true;
        }
        const n = self.units.len;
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
        if (key.is(.enter) or key.matches('t', .{})) {
            self.trace_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CompilerTimings, event: MouseEvent, area: Rect) bool {
        const n = self.units.len;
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
            const hdr_rows: u16 = @intFromBool(has_hdr);
            const has_leg = self.show_legend and area.height > hdr_rows + 1;
            const top_rows: u16 = hdr_rows + @as(u16, @intFromBool(has_leg));
            const body = rows.below(area, top_rows);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.trace_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CompilerTimings, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.units.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const prs_st = self.parse_info_style.over(self.style);
        const sem_st = self.sema_accent_style.over(self.style);
        const cgn_st = self.codegen_success_style.over(self.style);
        const bck_st = self.backend_warning_style.over(self.style);
        const lnk_st = self.link_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var max_ms: u64 = 1;
        for (self.units) |u| {
            const tot = unitTotalMs(u);
            if (tot > max_ms) max_ms = tot;
        }

        var cur_y: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}ms total · {d} units",
                .{ self.totalBuildMs(), n },
                prs_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_legend and cur_y + 1 < area.height) {
            var leg = rows.rowRect(area, cur_y);
            const su = self.units[sel];
            leg = rows.rightFmt(
                leg,
                6,
                "s:{d} c:{d} b:{d} l:{d}ms",
                .{ su.sema_ms, su.codegen_ms, su.backend_ms, su.link_ms },
                meta,
                buf,
            );
            leg = rows.left(leg, "+prs ", prs_st, buf);
            leg = rows.left(leg, "░sem ", sem_st, buf);
            leg = rows.left(leg, "▒cgn ", cgn_st, buf);
            leg = rows.left(leg, "▓lvm ", bck_st, buf);
            rows.cut(leg, "█lnk", lnk_st, buf);
            cur_y += 1;
        }

        const body = rows.below(area, cur_y);
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const un = self.units[idx];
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
            if (self.show_dominant) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{dominantPhase(un)}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d:>4}ms", .{unitTotalMs(un)}, bck_st, buf);

            var ubuf: [20]u8 = undefined;
            const utxt = std.fmt.bufPrint(&ubuf, "{s:<12} ", .{un.unit_name}) catch un.unit_name;
            rem = rows.left(
                rem,
                utxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width < 4) continue;
            var cx: u16 = 0;
            while (cx < rem.width) : (cx += 1) {
                _ = buf.setCell(rem.x + cx, y, "·", trk_st);
            }

            const phases = [5]struct { ms: u64, gl: []const u8, st: Style }{
                .{ .ms = un.parse_ms, .gl = "+", .st = prs_st },
                .{ .ms = un.sema_ms, .gl = "░", .st = sem_st },
                .{ .ms = un.codegen_ms, .gl = "▒", .st = cgn_st },
                .{ .ms = un.backend_ms, .gl = "▓", .st = bck_st },
                .{ .ms = un.link_ms, .gl = "█", .st = lnk_st },
            };
            var acc: u64 = 0;
            var pos_x: u16 = 0;
            for (phases) |ph| {
                if (ph.ms == 0 or pos_x >= rem.width) continue;
                acc +|= ph.ms;
                const clamped: u64 = @min(acc, max_ms);
                var end_x: u16 = @intCast((clamped * rem.width) / max_ms);
                if (end_x <= pos_x and pos_x < rem.width) end_x = pos_x + 1;
                while (pos_x < end_x and pos_x < rem.width) : (pos_x += 1) {
                    _ = buf.setCell(rem.x + pos_x, y, ph.gl, ph.st);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "compiler timings identifies dominant phase and sums total compile time" {
    var ct: CompilerTimings = .{
        .title = "Zig Timings: bistro",
        .units = &.{
            .{ .unit_name = "libsauce", .parse_ms = 24, .sema_ms = 140, .codegen_ms = 90, .backend_ms = 420, .link_ms = 35 },
            .{ .unit_name = "bistro-bin", .parse_ms = 12, .sema_ms = 65, .codegen_ms = 40, .backend_ms = 110, .link_ms = 190 },
        },
    };
    try testing.expectEqualStrings("lvm", CompilerTimings.dominantPhase(ct.units[0]));
    try testing.expectEqualStrings("lnk", CompilerTimings.dominantPhase(ct.units[1]));
    try testing.expectEqual(@as(u64, 1126), ct.totalBuildMs());
    try testing.expect(ct.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ct.selected);
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expectEqual(@as(?usize, 1), ct.takeTrace());
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!ct.show_legend);
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!ct.show_dominant);
    try testing.expect(ct.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), ct.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    ct.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, ct, "");
    try expectRender(testing.allocator, 1, 1, CompilerTimings{}, "N");
}
