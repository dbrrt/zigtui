//! `ResourceQuotaTable`: namespace CPU, memory, GPU, and object-count quota
//! table with hard limits and request utilization bars.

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

pub const NamespaceQuotaRow = struct {
    resource_name: []const u8,
    used_amount: u32 = 0,
    hard_limit: u32 = 100,
    unit: []const u8 = "",
};

pub const ResourceQuotaTable = struct {
    namespace_title: []const u8 = "ResourceQuota: prod",
    warn_pct: u8 = 80,
    quotas: []const NamespaceQuotaRow = &.{},
    selected: usize = 0,
    bump_requested: ?usize = null,
    show_percentages: bool = true,
    show_raw_limits: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No namespace quotas defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    near_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    exhausted_danger_style: Style = Style.default.withFg(.red).withBold(),
    stat_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rowPct(q: NamespaceQuotaRow) u32 {
        const lim: u64 = @max(q.hard_limit, 1);
        return @intCast(@min((@as(u64, q.used_amount) * 100) / lim, 999));
    }

    pub fn pressuredCount(self: ResourceQuotaTable) usize {
        var count: usize = 0;
        for (self.quotas) |q| {
            if (rowPct(q) >= self.warn_pct) count += 1;
        }
        return count;
    }

    pub fn takeBump(self: *ResourceQuotaTable) ?usize {
        const b = self.bump_requested;
        self.bump_requested = null;
        return b;
    }

    pub fn handleKey(self: *ResourceQuotaTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_percentages = !self.show_percentages;
            return true;
        }
        if (key.matches('l', .{})) {
            self.show_raw_limits = !self.show_raw_limits;
            return true;
        }
        const n = self.quotas.len;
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
        if (key.is(.enter) or key.matches('b', .{})) {
            self.bump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ResourceQuotaTable, event: MouseEvent, area: Rect) bool {
        const n = self.quotas.len;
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
            if (next == cur) self.bump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ResourceQuotaTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.quotas.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const wrn_st = self.near_warning_style.over(self.style);
        const exh_st = self.exhausted_danger_style.over(self.style);
        const st_st = self.stat_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const hot = self.pressuredCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} quotas · {d} high",
                .{ n, hot },
                if (hot > 0) wrn_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.namespace_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const q = self.quotas[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = rowPct(q);
            const row_st = if (pct >= 100) exh_st else if (pct >= self.warn_pct) wrn_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_percentages) {
                rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, row_st, buf);
            }
            if (self.show_raw_limits) {
                rem = rows.rightFmt(rem, 6, " {d}/{d}{s}", .{ q.used_amount, q.hard_limit, q.unit }, st_st, buf);
            }

            var rbuf: [20]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, "{s:<12} ", .{q.resource_name}) catch q.resource_name;
            rem = rows.left(
                rem,
                rtxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width < 4) continue;
            const lim: u64 = @max(q.hard_limit, 1);
            const filled: u16 = @intCast(@min((@as(u64, q.used_amount) * rem.width) / lim, rem.width));
            var cx: u16 = 0;
            while (cx < rem.width) : (cx += 1) {
                _ = buf.setCell(
                    rem.x + cx,
                    y,
                    if (cx < filled) "█" else "░",
                    if (cx < filled) row_st else trk_st,
                );
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "resource quota table flags pressured quotas and toggles raw limits and percentages" {
    var rq: ResourceQuotaTable = .{
        .namespace_title = "Quota: kitchen-prod",
        .warn_pct = 80,
        .quotas = &.{
            .{ .resource_name = "requests.cpu", .used_amount = 28, .hard_limit = 32, .unit = "c" },
            .{ .resource_name = "pods", .used_amount = 40, .hard_limit = 100 },
        },
    };
    try testing.expectEqual(@as(usize, 1), rq.pressuredCount());
    try testing.expect(rq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rq.selected);
    try testing.expect(rq.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expectEqual(@as(?usize, 1), rq.takeBump());
    try testing.expect(rq.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!rq.show_percentages);
    try testing.expect(rq.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!rq.show_raw_limits);
    try testing.expect(rq.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rq, "");
    try expectRender(testing.allocator, 1, 1, ResourceQuotaTable{}, "N");
}
