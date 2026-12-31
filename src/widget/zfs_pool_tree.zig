//! `ZfsPoolTree`: OpenZFS pool vdev hierarchy (`mirror`, `raidz2`, `cache`,
//! `log`) tracking `R`/`W`/`CKSUM` error counters, scrub status, and vdev state.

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

pub const ZfsVdevHealth = enum {
    online,
    degraded_resilver,
    faulted_offline,
};

pub const ZfsVdevNodeRow = struct {
    depth: u8 = 0,
    vdev_name: []const u8,
    read_errs: u16 = 0,
    write_errs: u16 = 0,
    cksum_errs: u16 = 0,
    alloc_note: []const u8 = "",
    health: ZfsVdevHealth = .online,
};

pub const ZfsPoolTree = struct {
    pool_title: []const u8 = "zpool: tank (scrub 82% @ 1.4G/s)",
    vdevs: []const ZfsVdevNodeRow = &.{},
    selected: usize = 0,
    scrub_requested: ?usize = null,
    show_err_triplets: bool = true,
    show_alloc: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ZFS pool vdevs imported",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    online_success_style: Style = Style.default.withFg(.green).withBold(),
    degraded_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    faulted_danger_style: Style = Style.default.withFg(.red).withBold(),
    alloc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthBadge(h: ZfsVdevHealth) []const u8 {
        return switch (h) {
            .online => "ONLINE",
            .degraded_resilver => "DEGRAD",
            .faulted_offline => "FAULT ",
        };
    }

    pub fn nonOnlineCount(self: ZfsPoolTree) usize {
        var count: usize = 0;
        for (self.vdevs) |vd| {
            if (vd.health != .online or vd.cksum_errs > 0) count += 1;
        }
        return count;
    }

    pub fn takeScrub(self: *ZfsPoolTree) ?usize {
        const req = self.scrub_requested;
        self.scrub_requested = null;
        return req;
    }

    pub fn handleKey(self: *ZfsPoolTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_err_triplets = !self.show_err_triplets;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_alloc = !self.show_alloc;
            return true;
        }
        const n = self.vdevs.len;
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
        if (key.is(.enter) or key.matches('s', .{})) {
            self.scrub_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ZfsPoolTree, event: MouseEvent, area: Rect) bool {
        const n = self.vdevs.len;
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
            if (next == cur) self.scrub_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ZfsPoolTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.vdevs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.online_success_style.over(self.style);
        const deg_st = self.degraded_warning_style.over(self.style);
        const flt_st = self.faulted_danger_style.over(self.style);
        const alc_st = self.alloc_info_style.over(self.style);
        const issues = self.nonOnlineCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} online",
                .{ n -| issues, n },
                if (issues > 0) deg_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.pool_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const vd = self.vdevs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const h_st = switch (vd.health) {
                .online => ok_st,
                .degraded_resilver => deg_st,
                .faulted_offline => flt_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{healthBadge(vd.health)}, h_st, buf);

            if (self.show_err_triplets) {
                const any_err = (vd.read_errs > 0 or vd.write_errs > 0 or vd.cksum_errs > 0);
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}/{d}/{d}",
                    .{ vd.read_errs, vd.write_errs, vd.cksum_errs },
                    if (any_err) flt_st else meta,
                    buf,
                );
            }
            if (self.show_alloc and vd.alloc_note.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{vd.alloc_note}, alc_st, buf);
            }

            const indent: u8 = @min(vd.depth, 3);
            const prefix: []const u8 = switch (indent) {
                0 => "● ",
                1 => "├─",
                2 => "  └─",
                else => "    └─",
            };
            rem = rows.left(rem, prefix, meta, buf);

            rows.cut(
                rem,
                vd.vdev_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "zfs pool tree flags degraded vdevs and toggles error triplets and alloc" {
    var zpt: ZfsPoolTree = .{
        .vdevs = &.{
            .{ .depth = 0, .vdev_name = "raidz2-0", .alloc_note = "3.4T/8T", .health = .degraded_resilver },
            .{ .depth = 1, .vdev_name = "nvme0n1", .cksum_errs = 0, .alloc_note = "OK", .health = .online },
        },
    };
    try testing.expectEqual(@as(usize, 1), zpt.nonOnlineCount());
    try testing.expect(zpt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), zpt.selected);
    try testing.expect(zpt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), zpt.takeScrub());
    try testing.expect(zpt.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!zpt.show_err_triplets);
    try testing.expect(zpt.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!zpt.show_alloc);
    try testing.expect(zpt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), zpt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    zpt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, zpt, "");
    try expectRender(testing.allocator, 1, 1, ZfsPoolTree{}, "N");
}
