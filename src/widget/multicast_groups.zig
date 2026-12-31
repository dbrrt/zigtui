//! `MulticastGroups`: joined IGMPv3/MLDv2/PIM-SSM multicast group memberships
//! table showing group address, source filter, interface, and stream bitrate.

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

pub const McastProtocolKind = enum {
    igmp_v3,
    mld_v2,
    pim_ssm,
};

pub const MulticastGroupRow = struct {
    group_addr: []const u8,
    source_addr: []const u8 = "*",
    iface: []const u8 = "eth0",
    proto: McastProtocolKind = .igmp_v3,
    bitrate_kbps: u32 = 0,
    subscribers: u16 = 1,
};

pub const MulticastGroups = struct {
    title: []const u8 = "IGMP / MLD Multicast Groups",
    groups: []const MulticastGroupRow = &.{},
    selected: usize = 0,
    leave_requested: ?usize = null,
    show_sources: bool = true,
    show_bitrates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active multicast memberships",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    idle_warning_style: Style = Style.default.withFg(.yellow),
    iface_info_style: Style = Style.default.withFg(.cyan),
    proto_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn protoBadge(p: McastProtocolKind) []const u8 {
        return switch (p) {
            .igmp_v3 => "IGMP3",
            .mld_v2 => "MLDv2",
            .pim_ssm => "SSM  ",
        };
    }

    pub fn totalBitrateKbps(self: MulticastGroups) u64 {
        var sum: u64 = 0;
        for (self.groups) |gr| {
            sum +|= gr.bitrate_kbps;
        }
        return sum;
    }

    pub fn takeLeave(self: *MulticastGroups) ?usize {
        const req = self.leave_requested;
        self.leave_requested = null;
        return req;
    }

    pub fn handleKey(self: *MulticastGroups, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_sources = !self.show_sources;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bitrates = !self.show_bitrates;
            return true;
        }
        const n = self.groups.len;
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
            self.leave_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MulticastGroups, event: MouseEvent, area: Rect) bool {
        const n = self.groups.len;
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
            if (next == cur) self.leave_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MulticastGroups, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.groups.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const idl_st = self.idle_warning_style.over(self.style);
        const if_st = self.iface_info_style.over(self.style);
        const pr_st = self.proto_accent_style.over(self.style);
        const total_kbps = self.totalBitrateKbps();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} grp | {d}kbps",
                .{ n, total_kbps },
                act_st,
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
            const gr = self.groups[idx];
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
            if (self.show_bitrates) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}kbps({d})",
                    .{ gr.bitrate_kbps, gr.subscribers },
                    if (gr.bitrate_kbps > 0) act_st else idl_st,
                    buf,
                );
            }
            rem = rows.rightFmt(rem, 6, " @{s}", .{gr.iface}, if_st, buf);
            if (self.show_sources) {
                rem = rows.rightFmt(rem, 6, " src:{s}", .{gr.source_addr}, meta, buf);
            }

            rem = rows.left(rem, protoBadge(gr.proto), pr_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                gr.group_addr,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "multicast groups sums total bitrate and toggles sources and bitrates" {
    var mg: MulticastGroups = .{
        .groups = &.{
            .{ .group_addr = "239.44.1.10", .source_addr = "10.44.1.5", .iface = "vlan10", .proto = .pim_ssm, .bitrate_kbps = 1_280, .subscribers = 6 },
            .{ .group_addr = "ff02::fb", .source_addr = "*", .iface = "eth0", .proto = .mld_v2, .bitrate_kbps = 14, .subscribers = 12 },
        },
    };
    try testing.expectEqual(@as(u64, 1_294), mg.totalBitrateKbps());
    try testing.expect(mg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mg.selected);
    try testing.expect(mg.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mg.takeLeave());
    try testing.expect(mg.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!mg.show_sources);
    try testing.expect(mg.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!mg.show_bitrates);
    try testing.expect(mg.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), mg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mg, "");
    try expectRender(testing.allocator, 1, 1, MulticastGroups{}, "N");
}
