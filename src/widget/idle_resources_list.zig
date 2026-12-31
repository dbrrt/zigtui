//! `IdleResourcesList`: unattached volumes, idle load balancers, and oversized
//! instances ranked by reclaimable monthly cloud savings.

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

pub const WasteResourceKind = enum {
    unattached_vol,
    idle_lb,
    oversized_vm,
    stale_snapshot,
};

pub const IdleResourceRow = struct {
    resource_id: []const u8,
    kind: WasteResourceKind = .unattached_vol,
    idle_age: []const u8 = "21d",
    savings_usd_mo: u32 = 120,
};

pub const IdleResourcesList = struct {
    title: []const u8 = "Reclaimable Cloud Waste",
    resources: []const IdleResourceRow = &.{},
    selected: usize = 0,
    reclaim_requested: ?usize = null,
    show_ages: bool = true,
    show_kinds: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No idle cloud resources detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    savings_success_style: Style = Style.default.withFg(.green).withBold(),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: WasteResourceKind) []const u8 {
        return switch (k) {
            .unattached_vol => "[EBS]  ",
            .idle_lb => "[ALB]  ",
            .oversized_vm => "[VM]   ",
            .stale_snapshot => "[SNAP] ",
        };
    }

    pub fn totalMonthlySavingsUsd(self: IdleResourcesList) u64 {
        var sum: u64 = 0;
        for (self.resources) |rs| sum +|= rs.savings_usd_mo;
        return sum;
    }

    pub fn takeReclaim(self: *IdleResourcesList) ?usize {
        const r = self.reclaim_requested;
        self.reclaim_requested = null;
        return r;
    }

    pub fn handleKey(self: *IdleResourcesList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_ages = !self.show_ages;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_kinds = !self.show_kinds;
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
        if (key.is(.enter) or key.matches('d', .{})) {
            self.reclaim_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IdleResourcesList, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.reclaim_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IdleResourcesList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.resources.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const sav_st = self.savings_success_style.over(self.style);
        const hi_st = self.high_warning_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "save ${d}/mo",
                .{self.totalMonthlySavingsUsd()},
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

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                6,
                " +${d}/mo",
                .{rs.savings_usd_mo},
                if (rs.savings_usd_mo >= 300) hi_st else sav_st,
                buf,
            );
            if (self.show_ages) {
                rem = rows.rightFmt(rem, 6, " idle:{s}", .{rs.idle_age}, meta, buf);
            }
            if (self.show_kinds) {
                rem = rows.left(rem, kindTag(rs.kind), knd_st, buf);
            }
            rows.cut(
                rem,
                rs.resource_id,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "idle resources list sums monthly savings and emits reclaim request" {
    var ir: IdleResourcesList = .{
        .resources = &.{
            .{ .resource_id = "vol-09a2-old-recipes", .kind = .unattached_vol, .idle_age = "38d", .savings_usd_mo = 420 },
            .{ .resource_id = "alb-staging-tacos", .kind = .idle_lb, .idle_age = "19d", .savings_usd_mo = 95 },
        },
    };
    try testing.expectEqual(@as(u64, 515), ir.totalMonthlySavingsUsd());
    try testing.expect(ir.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ir.selected);
    try testing.expect(ir.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expectEqual(@as(?usize, 1), ir.takeReclaim());
    try testing.expect(ir.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!ir.show_ages);
    try testing.expect(ir.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!ir.show_kinds);
    try testing.expect(ir.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ir.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ir.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ir, "");
    try expectRender(testing.allocator, 1, 1, IdleResourcesList{}, "N");
}
