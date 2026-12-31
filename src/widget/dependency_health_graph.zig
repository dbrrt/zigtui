//! `DependencyHealthGraph`: service call topology colored by real-time error
//! rate, p99 latency, and degraded downstream edges.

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

pub const ServiceCallEdge = struct {
    caller: []const u8,
    callee: []const u8,
    error_bp: u16 = 0,
    p99_ms: u32 = 12,
};

pub const DependencyHealthGraph = struct {
    topology_title: []const u8 = "Service Call Topology",
    warn_error_bp: u16 = 100,
    warn_p99_ms: u32 = 250,
    edges: []const ServiceCallEdge = &.{},
    selected: usize = 0,
    trace_requested: ?usize = null,
    show_p99_latency: bool = true,
    show_error_rates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No service dependency edges",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    slow_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    broken_danger_style: Style = Style.default.withFg(.red).withBold(),
    edge_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn degradedEdgeCount(self: DependencyHealthGraph) usize {
        var count: usize = 0;
        for (self.edges) |ed| {
            if (ed.error_bp >= self.warn_error_bp or ed.p99_ms >= self.warn_p99_ms) count += 1;
        }
        return count;
    }

    pub fn takeTrace(self: *DependencyHealthGraph) ?usize {
        const t = self.trace_requested;
        self.trace_requested = null;
        return t;
    }

    pub fn handleKey(self: *DependencyHealthGraph, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_p99_latency = !self.show_p99_latency;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_error_rates = !self.show_error_rates;
            return true;
        }
        const n = self.edges.len;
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
            self.trace_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DependencyHealthGraph, event: MouseEvent, area: Rect) bool {
        const n = self.edges.len;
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
            if (next == cur) self.trace_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DependencyHealthGraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.edges.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.healthy_success_style.over(self.style);
        const slw_st = self.slow_warning_style.over(self.style);
        const brk_st = self.broken_danger_style.over(self.style);
        const edg_st = self.edge_info_style.over(self.style);
        const bad = self.degradedEdgeCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} edges · {d} degraded",
                .{ n, bad },
                if (bad > 0) brk_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.topology_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ed = self.edges[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_err = ed.error_bp >= self.warn_error_bp;
            const is_slow = ed.p99_ms >= self.warn_p99_ms;
            const row_st = if (is_err) brk_st else if (is_slow) slw_st else ok_st;
            const badge = if (is_err) "[✕ERR] " else if (is_slow) "[~SLW] " else "[✓OK]  ";

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_p99_latency) {
                rem = rows.rightFmt(rem, 6, " p99:{d}ms", .{ed.p99_ms}, if (is_slow) slw_st else meta, buf);
            }
            if (self.show_error_rates) {
                const bp: u32 = @min(ed.error_bp, 10000);
                rem = rows.rightFmt(rem, 6, " {d}.{d}%", .{ bp / 100, (bp % 100) / 10 }, row_st, buf);
            }

            rem = rows.left(rem, badge, row_st, buf);
            var ebuf: [56]u8 = undefined;
            const etxt = std.fmt.bufPrint(&ebuf, "{s} ──▸ {s}", .{ ed.caller, ed.callee }) catch ed.caller;
            rows.cut(
                rem,
                etxt,
                if (is_sel) self.selected_style.over(self.style) else edg_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dependency health graph flags degraded downstream edges and toggles p99 and error rates" {
    var dg: DependencyHealthGraph = .{
        .topology_title = "Topology: bistro-mesh",
        .edges = &.{
            .{ .caller = "pos-edge", .callee = "order-api", .error_bp = 15, .p99_ms = 34 },
            .{ .caller = "order-api", .callee = "pg-recipes", .error_bp = 420, .p99_ms = 610 },
        },
    };
    try testing.expectEqual(@as(usize, 1), dg.degradedEdgeCount());
    try testing.expect(dg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dg.selected);
    try testing.expect(dg.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dg.takeTrace());
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!dg.show_p99_latency);
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!dg.show_error_rates);
    try testing.expect(dg.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dg, "");
    try expectRender(testing.allocator, 1, 1, DependencyHealthGraph{}, "N");
}
