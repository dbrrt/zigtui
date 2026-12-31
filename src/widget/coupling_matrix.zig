//! `CouplingMatrix`: afferent (`Ca`) and efferent (`Ce`) package coupling and
//! Martin instability (`I`) grid highlighting cyclic and entangled module pairs.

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

pub const ModuleCoupling = struct {
    module: []const u8,
    afferent_ca: u16 = 0,
    efferent_ce: u16 = 0,
    cycle: bool = false,
    edges: []const u16 = &.{},
};

pub const CouplingMatrix = struct {
    title: []const u8 = "Package Coupling",
    modules: []const ModuleCoupling = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_instability: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No package coupling data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stable_success_style: Style = Style.default.withFg(.green),
    mid_info_style: Style = Style.default.withFg(.cyan),
    unstable_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cycle_danger_style: Style = Style.default.withFg(.red).withBold(),
    edge_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cycleCount(self: CouplingMatrix) usize {
        var count: usize = 0;
        for (self.modules) |m| {
            if (m.cycle) count += 1;
        }
        return count;
    }

    pub fn instability(mc: ModuleCoupling) f32 {
        const total: u32 = @as(u32, mc.afferent_ca) + @as(u32, mc.efferent_ce);
        if (total == 0) return 0.0;
        return @as(f32, @floatFromInt(mc.efferent_ce)) / @as(f32, @floatFromInt(total));
    }

    pub fn takeInspect(self: *CouplingMatrix) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *CouplingMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_instability = !self.show_instability;
            return true;
        }
        const n = self.modules.len;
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

    pub fn handleMouse(self: *CouplingMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.modules.len;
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

    pub fn render(self: CouplingMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.modules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const stb_st = self.stable_success_style.over(self.style);
        const mid_st = self.mid_info_style.over(self.style);
        const uns_st = self.unstable_warning_style.over(self.style);
        const cyc_st = self.cycle_danger_style.over(self.style);
        const edg_st = self.edge_accent_style.over(self.style);

        const cyc_n = self.cycleCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (cyc_n > 0) {
                hdr = rows.rightFmt(hdr, 6, "{d} cyclic / {d} pkgs", .{ cyc_n, n }, cyc_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "acyclic ({d} pkgs)", .{n}, stb_st, buf);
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
            const mc = self.modules[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const inst = instability(mc);
            const i_st = if (mc.cycle) cyc_st else if (inst >= 0.7) uns_st else if (inst >= 0.35) mid_st else stb_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_instability) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " Ca:{d:>2} Ce:{d:>2} I:{d:.2}",
                    .{ mc.afferent_ca, mc.efferent_ce, inst },
                    i_st,
                    buf,
                );
            } else {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " Ca:{d:>2} Ce:{d:>2}",
                    .{ mc.afferent_ca, mc.efferent_ce },
                    meta,
                    buf,
                );
            }

            rem = rows.left(
                rem,
                if (mc.cycle) "[!CYC] " else "[ OK ] ",
                if (mc.cycle) cyc_st else stb_st,
                buf,
            );

            var mbuf: [24]u8 = undefined;
            const mtxt = std.fmt.bufPrint(&mbuf, "{s:<10} ", .{mc.module}) catch mc.module;
            rem = rows.left(
                rem,
                mtxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            for (mc.edges) |ed| {
                if (rem.width < 3) break;
                var ebuf: [8]u8 = undefined;
                const etxt = if (ed == 0)
                    " · "
                else if (ed >= 5)
                    std.fmt.bufPrint(&ebuf, "*{d}*", .{@min(ed, 9)}) catch "*9*"
                else
                    std.fmt.bufPrint(&ebuf, " {d} ", .{ed}) catch " 1 ";
                rem = rows.left(rem, etxt, if (ed >= 5) uns_st else if (ed > 0) edg_st else meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "coupling matrix computes Martin instability and counts cyclic packages" {
    var cm: CouplingMatrix = .{
        .modules = &.{
            .{ .module = "stock", .afferent_ca = 12, .efferent_ce = 2, .edges = &.{ 0, 1, 1, 0 } },
            .{ .module = "sauce", .afferent_ca = 5, .efferent_ce = 7, .cycle = true, .edges = &.{ 4, 0, 6, 1 } },
            .{ .module = "menu_ui", .afferent_ca = 1, .efferent_ce = 9, .edges = &.{ 2, 5, 0, 2 } },
        },
    };
    try testing.expectEqual(@as(usize, 1), cm.cycleCount());
    try testing.expect(CouplingMatrix.instability(cm.modules[2]) > 0.8);
    try testing.expect(cm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cm.selected);
    try testing.expect(cm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cm.takeInspect());
    try testing.expect(cm.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!cm.show_instability);
    try testing.expect(cm.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), cm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cm, "");
    try expectRender(testing.allocator, 1, 1, CouplingMatrix{}, "N");
}
