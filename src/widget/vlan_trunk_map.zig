//! `VlanTrunkMap`: switch port-by-VLAN 802.1Q tagging matrix (`U` untagged,
//! `T` tagged trunk, `✕` STP blocked, `.` non-member) with link-speed and PVID badges.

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

pub const VlanTagMode = enum {
    untagged_pvid,
    tagged_trunk,
    stp_blocked,
    not_member,
};

pub const SwitchPortVlanRow = struct {
    port_name: []const u8,
    speed_badge: []const u8 = "1G",
    pvid: u16 = 10,
    vlan_cells: [4]VlanTagMode = .{ .untagged_pvid, .not_member, .not_member, .not_member },
};

pub const VlanTrunkMap = struct {
    switch_title: []const u8 = "VLAN Trunk Map: sw-bistro-01",
    vlan_ids: [4]u16 = .{ 10, 20, 30, 99 },
    ports: []const SwitchPortVlanRow = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_speed: bool = true,
    show_pvid: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No switch trunk ports configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    untagged_success_style: Style = Style.default.withFg(.green).withBold(),
    tagged_info_style: Style = Style.default.withFg(.cyan).withBold(),
    blocked_danger_style: Style = Style.default.withFg(.red).withBold(),
    speed_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeCell(m: VlanTagMode) []const u8 {
        return switch (m) {
            .untagged_pvid => "U",
            .tagged_trunk => "T",
            .stp_blocked => "✕",
            .not_member => ".",
        };
    }

    pub fn blockedPortCount(self: VlanTrunkMap) usize {
        var count: usize = 0;
        for (self.ports) |pt| {
            var has_blk = false;
            for (pt.vlan_cells) |mc| {
                if (mc == .stp_blocked) has_blk = true;
            }
            if (has_blk) count += 1;
        }
        return count;
    }

    pub fn takeEdit(self: *VlanTrunkMap) ?usize {
        const req = self.edit_requested;
        self.edit_requested = null;
        return req;
    }

    pub fn handleKey(self: *VlanTrunkMap, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_speed = !self.show_speed;
            return true;
        }
        if (key.matches('v', .{})) {
            self.show_pvid = !self.show_pvid;
            return true;
        }
        const n = self.ports.len;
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
            self.edit_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *VlanTrunkMap, event: MouseEvent, area: Rect) bool {
        const n = self.ports.len;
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
            if (next == cur) self.edit_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: VlanTrunkMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.ports.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const unt_st = self.untagged_success_style.over(self.style);
        const tag_st = self.tagged_info_style.over(self.style);
        const blk_st = self.blocked_danger_style.over(self.style);
        const spd_st = self.speed_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "V{d}|V{d}|V{d}|V{d}",
                .{ self.vlan_ids[0], self.vlan_ids[1], self.vlan_ids[2], self.vlan_ids[3] },
                tag_st,
                buf,
            );
            rows.cut(hdr, self.switch_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pt = self.ports[idx];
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
            var ci: usize = pt.vlan_cells.len;
            while (ci > 0) {
                ci -= 1;
                const mc = pt.vlan_cells[ci];
                const cst = switch (mc) {
                    .untagged_pvid => unt_st,
                    .tagged_trunk => tag_st,
                    .stp_blocked => blk_st,
                    .not_member => meta,
                };
                rem = rows.rightFmt(rem, 6, " [{s}]", .{modeCell(mc)}, cst, buf);
            }

            if (self.show_pvid) {
                rem = rows.rightFmt(rem, 6, " pv:{d}", .{pt.pvid}, meta, buf);
            }
            if (self.show_speed and pt.speed_badge.len > 0) {
                var sbuf: [16]u8 = undefined;
                const stxt = std.fmt.bufPrint(&sbuf, "{s} ", .{pt.speed_badge}) catch "";
                rem = rows.left(rem, stxt, spd_st, buf);
            }

            rows.cut(
                rem,
                pt.port_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "vlan trunk map counts STP blocked ports and toggles speed and pvid" {
    var vt: VlanTrunkMap = .{
        .ports = &.{
            .{ .port_name = "ge-0/0/1(uplink)", .speed_badge = "10G", .pvid = 10, .vlan_cells = .{ .untagged_pvid, .tagged_trunk, .tagged_trunk, .tagged_trunk } },
            .{ .port_name = "ge-0/0/8(ring)", .speed_badge = "1G", .pvid = 20, .vlan_cells = .{ .not_member, .stp_blocked, .not_member, .not_member } },
        },
    };
    try testing.expectEqual(@as(usize, 1), vt.blockedPortCount());
    try testing.expect(vt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), vt.selected);
    try testing.expect(vt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), vt.takeEdit());
    try testing.expect(vt.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!vt.show_speed);
    try testing.expect(vt.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!vt.show_pvid);
    try testing.expect(vt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), vt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    vt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, vt, "");
    try expectRender(testing.allocator, 1, 1, VlanTrunkMap{}, "N");
}
