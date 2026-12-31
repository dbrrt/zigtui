//! `GraphqlTraceCard`: federated GraphQL resolver execution waterfall exposing
//! N+1 resolver fan-out counts, subgraph hops, span durations, and field errors.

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

pub const GraphqlResolverSpan = struct {
    field_path: []const u8,
    subgraph_name: []const u8 = "monolith",
    start_ms: u32 = 0,
    duration_ms: u32 = 1,
    fanout_calls: u16 = 1,
    has_error: bool = false,
};

pub const GraphqlTraceCard = struct {
    operation_title: []const u8 = "GQL query DinnerTicketDetail (48ms)",
    total_duration_ms: u32 = 48,
    spans: []const GraphqlResolverSpan = &.{},
    selected: usize = 0,
    drill_requested: ?usize = null,
    show_subgraphs: bool = true,
    show_waterfall: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GraphQL resolver spans",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    nplus1_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    subgraph_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn nPlusOneCount(self: GraphqlTraceCard) usize {
        var count: usize = 0;
        for (self.spans) |sp| {
            if (sp.fanout_calls > 3) count += 1;
        }
        return count;
    }

    pub fn takeDrill(self: *GraphqlTraceCard) ?usize {
        const req = self.drill_requested;
        self.drill_requested = null;
        return req;
    }

    pub fn handleKey(self: *GraphqlTraceCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('g', .{})) {
            self.show_subgraphs = !self.show_subgraphs;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_waterfall = !self.show_waterfall;
            return true;
        }
        const n = self.spans.len;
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
            self.drill_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *GraphqlTraceCard, event: MouseEvent, area: Rect) bool {
        const n = self.spans.len;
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
            if (next == cur) self.drill_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: GraphqlTraceCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.spans.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.fast_success_style.over(self.style);
        const np1_st = self.nplus1_warning_style.over(self.style);
        const err_st = self.error_danger_style.over(self.style);
        const sub_st = self.subgraph_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const np1_cnt = self.nPlusOneCount();

        var max_end: u64 = @max(@as(u64, self.total_duration_ms), 1);
        for (self.spans) |sp| {
            const end_t = @as(u64, sp.start_ms) +| @as(u64, sp.duration_ms);
            if (end_t > max_end) max_end = end_t;
        }

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} spans | N+1:{d}",
                .{ n, np1_cnt },
                if (np1_cnt > 0) np1_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.operation_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sp = self.spans[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const sp_st = if (sp.has_error)
                err_st
            else if (sp.fanout_calls > 3)
                np1_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                6,
                " x{d} {d}ms",
                .{ sp.fanout_calls, sp.duration_ms },
                sp_st,
                buf,
            );

            if (self.show_waterfall and rem.width > 16) {
                const bw: u16 = 6;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const s_col: u16 = @intCast(@min(@as(u64, bw - 1), (@as(u64, sp.start_ms) * bw) / max_end));
                const end_ms: u64 = @as(u64, sp.start_ms) +| @max(@as(u64, sp.duration_ms), 1);
                const e_raw: u16 = @intCast(@min(@as(u64, bw), (end_ms * bw + max_end - 1) / max_end));
                const e_col: u16 = @max(s_col + 1, e_raw);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    const active = bi >= s_col and bi < e_col;
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (active) "█" else "░",
                        if (active) sp_st else trk_st,
                    );
                }
            }

            if (self.show_subgraphs and sp.subgraph_name.len > 0) {
                rem = rows.rightFmt(rem, 6, " @{s} ", .{sp.subgraph_name}, sub_st, buf);
            }

            rem = rows.left(rem, if (sp.has_error) "✕ " else "• ", sp_st, buf);
            rows.cut(
                rem,
                sp.field_path,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "graphql trace card detects n+1 fanout and toggles subgraphs and waterfall" {
    var gtc: GraphqlTraceCard = .{
        .total_duration_ms = 40,
        .spans = &.{
            .{ .field_path = "Query.ticket", .subgraph_name = "orders", .start_ms = 0, .duration_ms = 8, .fanout_calls = 1 },
            .{ .field_path = "Course.winePairing", .subgraph_name = "cellar", .start_ms = 8, .duration_ms = 29, .fanout_calls = 14 },
        },
    };
    try testing.expectEqual(@as(usize, 1), gtc.nPlusOneCount());
    try testing.expect(gtc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), gtc.selected);
    try testing.expect(gtc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), gtc.takeDrill());
    try testing.expect(gtc.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!gtc.show_subgraphs);
    try testing.expect(gtc.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!gtc.show_waterfall);
    try testing.expect(gtc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), gtc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    gtc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, gtc, "");
    try expectRender(testing.allocator, 1, 1, GraphqlTraceCard{}, "N");
}
