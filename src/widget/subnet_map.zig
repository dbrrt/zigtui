//! `SubnetMap`: visual CIDR address-space IPAM block map showing allocated
//! child subnets, free address gaps, and per-subnet utilization bars.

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

pub const SubnetBlockStatus = enum {
    allocated,
    reserved_infra,
    free_gap,
};

pub const ChildSubnetRow = struct {
    cidr_block: []const u8,
    purpose: []const u8,
    status: SubnetBlockStatus = .allocated,
    used_pct: u8 = 0,
};

pub const SubnetMap = struct {
    supernet_title: []const u8 = "IPAM Supernet 10.44.0.0/16",
    high_util_pct: u8 = 85,
    subnets: []const ChildSubnetRow = &.{},
    selected: usize = 0,
    carve_requested: ?usize = null,
    show_bars: bool = true,
    show_purpose: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No child CIDR blocks allocated",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    free_success_style: Style = Style.default.withFg(.green),
    dense_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cidr_info_style: Style = Style.default.withFg(.cyan),
    reserved_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn freeBlockCount(self: SubnetMap) usize {
        var count: usize = 0;
        for (self.subnets) |sn| {
            if (sn.status == .free_gap) count += 1;
        }
        return count;
    }

    pub fn takeCarve(self: *SubnetMap) ?usize {
        const req = self.carve_requested;
        self.carve_requested = null;
        return req;
    }

    pub fn handleKey(self: *SubnetMap, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_purpose = !self.show_purpose;
            return true;
        }
        const n = self.subnets.len;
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
            self.carve_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SubnetMap, event: MouseEvent, area: Rect) bool {
        const n = self.subnets.len;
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
            if (next == cur) self.carve_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SubnetMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.subnets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const fre_st = self.free_success_style.over(self.style);
        const wrn_st = self.dense_warning_style.over(self.style);
        const cdr_st = self.cidr_info_style.over(self.style);
        const rsv_st = self.reserved_accent_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const free_cnt = self.freeBlockCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} blocks | {d} free",
                .{ n, free_cnt },
                if (free_cnt > 0) fre_st else wrn_st,
                buf,
            );
            rows.cut(hdr, self.supernet_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sn = self.subnets[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct: u8 = std.math.clamp(sn.used_pct, 0, 100);
            const bar_st = switch (sn.status) {
                .free_gap => fre_st,
                .reserved_infra => rsv_st,
                .allocated => if (pct >= self.high_util_pct) wrn_st else cdr_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (sn.status == .free_gap) {
                rem = rows.right(rem, " [FREE]", 6, fre_st, buf);
            } else {
                rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, bar_st, buf);
            }

            if (self.show_bars and rem.width > 16) {
                const bw: u16 = 6;
                const bx = rem.x + rem.width - bw;
                rem.width -= bw;
                const filled: u16 = @intCast((@as(usize, pct) * bw + 50) / 100);
                var bi: u16 = 0;
                while (bi < bw) : (bi += 1) {
                    _ = buf.setCell(
                        bx + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) bar_st else trk_st,
                    );
                }
            }

            if (self.show_purpose and sn.purpose.len > 0) {
                rem = rows.rightFmt(rem, 8, " ({s}) ", .{sn.purpose}, meta, buf);
            }

            rows.cut(
                rem,
                sn.cidr_block,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "subnet map counts free CIDR gaps and toggles bars and purpose tags" {
    var sm: SubnetMap = .{
        .subnets = &.{
            .{ .cidr_block = "10.44.10.0/24", .purpose = "kitchen-pos", .status = .allocated, .used_pct = 91 },
            .{ .cidr_block = "10.44.11.0/24", .purpose = "unallocated", .status = .free_gap, .used_pct = 0 },
        },
    };
    try testing.expectEqual(@as(usize, 1), sm.freeBlockCount());
    try testing.expect(sm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sm.selected);
    try testing.expect(sm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), sm.takeCarve());
    try testing.expect(sm.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!sm.show_bars);
    try testing.expect(sm.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!sm.show_purpose);
    try testing.expect(sm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sm, "");
    try expectRender(testing.allocator, 1, 1, SubnetMap{}, "N");
}
