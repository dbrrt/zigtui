//! `RetryBudgetMeter`: client-side retry amplification gauge comparing primary
//! request RPS, retry ratio `%` against budget cap, and circuit-breaker trips.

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

pub const UpstreamRetryRow = struct {
    upstream_name: []const u8,
    primary_rps: u32 = 120,
    retry_ratio_pct: u8 = 4,
    budget_cap_pct: u8 = 20,
    circuit_trips: u16 = 0,
};

pub const RetryBudgetMeter = struct {
    title: []const u8 = "Client Retry Budgets",
    upstreams: []const UpstreamRetryRow = &.{},
    selected: usize = 0,
    trip_reset_requested: ?usize = null,
    show_rps: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No upstream retry budgets",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    within_success_style: Style = Style.default.withFg(.green),
    amplified_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    tripped_danger_style: Style = Style.default.withFg(.red).withBold(),
    rps_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn exhaustedCount(self: RetryBudgetMeter) usize {
        var count: usize = 0;
        for (self.upstreams) |up| {
            if (up.circuit_trips > 0 or up.retry_ratio_pct >= up.budget_cap_pct) count += 1;
        }
        return count;
    }

    pub fn takeTripReset(self: *RetryBudgetMeter) ?usize {
        const req = self.trip_reset_requested;
        self.trip_reset_requested = null;
        return req;
    }

    pub fn handleKey(self: *RetryBudgetMeter, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_rps = !self.show_rps;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.upstreams.len;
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
            self.trip_reset_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RetryBudgetMeter, event: MouseEvent, area: Rect) bool {
        const n = self.upstreams.len;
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
            if (next == cur) self.trip_reset_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RetryBudgetMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.upstreams.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.within_success_style.over(self.style);
        const wrn_st = self.amplified_warning_style.over(self.style);
        const trp_st = self.tripped_danger_style.over(self.style);
        const rps_st = self.rps_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const exhausted = self.exhaustedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} svc | {d} blown",
                .{ n, exhausted },
                if (exhausted > 0) trp_st else ok_st,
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
            const up = self.upstreams[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const cap: u8 = @max(up.budget_cap_pct, 1);
            const ratio: u8 = std.math.clamp(up.retry_ratio_pct, 0, 100);
            const row_st = if (up.circuit_trips > 0)
                trp_st
            else if (ratio >= cap)
                wrn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                6,
                " {d}/{d}% cb:{d}",
                .{ ratio, cap, up.circuit_trips },
                row_st,
                buf,
            );

            if (self.show_bars and rem.width > 16) {
                const bw: u16 = 5;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const scaled: usize = @min(@as(usize, 100), (@as(usize, ratio) * 100) / cap);
                const filled: u16 = @intCast((scaled * bw + 50) / 100);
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

            if (self.show_rps) {
                rem = rows.rightFmt(rem, 6, " {d}rps ", .{up.primary_rps}, rps_st, buf);
            }

            rows.cut(
                rem,
                up.upstream_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "retry budget meter counts exhausted budgets and toggles rps and bars" {
    var rbm: RetryBudgetMeter = .{
        .upstreams = &.{
            .{ .upstream_name = "orders-rpc", .primary_rps = 340, .retry_ratio_pct = 3, .budget_cap_pct = 20, .circuit_trips = 0 },
            .{ .upstream_name = "card-auth", .primary_rps = 85, .retry_ratio_pct = 24, .budget_cap_pct = 20, .circuit_trips = 2 },
        },
    };
    try testing.expectEqual(@as(usize, 1), rbm.exhaustedCount());
    try testing.expect(rbm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rbm.selected);
    try testing.expect(rbm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rbm.takeTripReset());
    try testing.expect(rbm.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!rbm.show_rps);
    try testing.expect(rbm.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!rbm.show_bars);
    try testing.expect(rbm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rbm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rbm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rbm, "");
    try expectRender(testing.allocator, 1, 1, RetryBudgetMeter{}, "N");
}
