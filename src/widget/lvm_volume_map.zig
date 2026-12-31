//! `LvmVolumeMap`: Physical Volume -> Volume Group -> Thin Pool -> Logical Volume
//! capacity and extent allocation map (`pvs`/`vgs`/`lvs`) with fill gauges.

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

pub const LvmTierKind = enum {
    pv_disk,
    vg_group,
    thin_pool,
    lv_volume,
};

pub const LvmEntityRow = struct {
    tier: LvmTierKind = .lv_volume,
    entity_name: []const u8,
    size_label: []const u8 = "200G",
    extents_note: []const u8 = "51200pe",
    used_pct: u8 = 50,
};

pub const LvmVolumeMap = struct {
    vg_title: []const u8 = "LVM2 Topology: vg_bistro",
    entities: []const LvmEntityRow = &.{},
    selected: usize = 0,
    extend_requested: ?usize = null,
    show_extents: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No LVM2 volume groups discovered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    roomy_success_style: Style = Style.default.withFg(.green),
    tight_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    full_danger_style: Style = Style.default.withFg(.red).withBold(),
    tier_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    size_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tierPrefix(t: LvmTierKind) []const u8 {
        return switch (t) {
            .pv_disk => "[PV] ",
            .vg_group => "[VG] ",
            .thin_pool => "├THN ",
            .lv_volume => "└LV  ",
        };
    }

    pub fn highWaterCount(self: LvmVolumeMap) usize {
        var count: usize = 0;
        for (self.entities) |en| {
            if (en.used_pct >= 85) count += 1;
        }
        return count;
    }

    pub fn takeExtend(self: *LvmVolumeMap) ?usize {
        const req = self.extend_requested;
        self.extend_requested = null;
        return req;
    }

    pub fn handleKey(self: *LvmVolumeMap, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_extents = !self.show_extents;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.entities.len;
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
            self.extend_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LvmVolumeMap, event: MouseEvent, area: Rect) bool {
        const n = self.entities.len;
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
            if (next == cur) self.extend_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LvmVolumeMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entities.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.roomy_success_style.over(self.style);
        const wrn_st = self.tight_warning_style.over(self.style);
        const bad_st = self.full_danger_style.over(self.style);
        const tr_st = self.tier_accent_style.over(self.style);
        const sz_st = self.size_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const hot = self.highWaterCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} vols | {d} >85%",
                .{ n, hot },
                if (hot > 0) wrn_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.vg_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const en = self.entities[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct: u8 = std.math.clamp(en.used_pct, 0, 100);
            const bar_st = if (pct >= 92) bad_st else if (pct >= 80) wrn_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}%", .{pct}, bar_st, buf);

            if (self.show_bars and rem.width > 16) {
                const bw: u16 = 5;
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

            if (self.show_extents and en.extents_note.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s} ", .{en.extents_note}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{en.size_label}, sz_st, buf);
            rem = rows.left(rem, tierPrefix(en.tier), tr_st, buf);

            rows.cut(
                rem,
                en.entity_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lvm volume map counts high-water volumes and toggles extents and bars" {
    var lvm: LvmVolumeMap = .{
        .entities = &.{
            .{ .tier = .vg_group, .entity_name = "vg_bistro", .size_label = "2.0T", .extents_note = "512k", .used_pct = 62 },
            .{ .tier = .thin_pool, .entity_name = "tp_pgwal", .size_label = "500G", .extents_note = "128k", .used_pct = 89 },
        },
    };
    try testing.expectEqual(@as(usize, 1), lvm.highWaterCount());
    try testing.expect(lvm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lvm.selected);
    try testing.expect(lvm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), lvm.takeExtend());
    try testing.expect(lvm.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!lvm.show_extents);
    try testing.expect(lvm.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!lvm.show_bars);
    try testing.expect(lvm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), lvm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lvm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lvm, "");
    try expectRender(testing.allocator, 1, 1, LvmVolumeMap{}, "N");
}
