//! `PvcVolumeList`: persistent volume claims table showing storage class,
//! access mode, bound PV name, used capacity `%`, and snapshot age.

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

pub const PvcAccessMode = enum {
    rwo,
    rwx,
    rox,
};

pub const PvcClaimRow = struct {
    claim_name: []const u8,
    storage_class: []const u8 = "gp3",
    access_mode: PvcAccessMode = .rwo,
    bound_pv: []const u8 = "",
    used_pct: u8 = 0,
    snapshot_age: []const u8 = "1h",
};

pub const PvcVolumeList = struct {
    namespace_title: []const u8 = "Persistent Volume Claims",
    warn_used_pct: u8 = 80,
    claims: []const PvcClaimRow = &.{},
    selected: usize = 0,
    snapshot_requested: ?usize = null,
    show_bound_pv: bool = true,
    show_snapshot_age: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No PVC claims found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green),
    full_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unbound_danger_style: Style = Style.default.withFg(.red).withBold(),
    class_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeLabel(m: PvcAccessMode) []const u8 {
        return switch (m) {
            .rwo => "RWO",
            .rwx => "RWX",
            .rox => "ROX",
        };
    }

    pub fn unboundCount(self: PvcVolumeList) usize {
        var count: usize = 0;
        for (self.claims) |cl| {
            if (cl.bound_pv.len == 0) count += 1;
        }
        return count;
    }

    pub fn takeSnapshot(self: *PvcVolumeList) ?usize {
        const s = self.snapshot_requested;
        self.snapshot_requested = null;
        return s;
    }

    pub fn handleKey(self: *PvcVolumeList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bound_pv = !self.show_bound_pv;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_snapshot_age = !self.show_snapshot_age;
            return true;
        }
        const n = self.claims.len;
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
            self.snapshot_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PvcVolumeList, event: MouseEvent, area: Rect) bool {
        const n = self.claims.len;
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
            if (next == cur) self.snapshot_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PvcVolumeList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.claims.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.healthy_success_style.over(self.style);
        const wrn_st = self.full_warning_style.over(self.style);
        const unb_st = self.unbound_danger_style.over(self.style);
        const cls_st = self.class_info_style.over(self.style);
        const unb = self.unboundCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} pvc · {d} unbound",
                .{ n, unb },
                if (unb > 0) unb_st else ok_st,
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
            const cl = self.claims[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct: u8 = @min(cl.used_pct, 100);
            const is_bound = cl.bound_pv.len > 0;
            const row_st = if (!is_bound) unb_st else if (pct >= self.warn_used_pct) wrn_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_snapshot_age) {
                rem = rows.rightFmt(rem, 6, " snap:{s}", .{cl.snapshot_age}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, row_st, buf);

            if (self.show_bound_pv) {
                if (is_bound) {
                    rem = rows.rightFmt(rem, 6, " ->{s}", .{cl.bound_pv}, meta, buf);
                } else {
                    rem = rows.right(rem, " [PEND]", 6, unb_st, buf);
                }
            }

            var cbuf: [24]u8 = undefined;
            const ctxt = std.fmt.bufPrint(&cbuf, "[{s}:{s}] ", .{ modeLabel(cl.access_mode), cl.storage_class }) catch "[PVC] ";
            rem = rows.left(rem, ctxt, cls_st, buf);

            rows.cut(
                rem,
                cl.claim_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pvc volume list flags unbound claims and triggers volume snapshot" {
    var pv: PvcVolumeList = .{
        .namespace_title = "PVCs: bistro-db",
        .claims = &.{
            .{ .claim_name = "pg-wal-0", .storage_class = "io2", .access_mode = .rwo, .bound_pv = "pv-8a1", .used_pct = 86, .snapshot_age = "15m" },
            .{ .claim_name = "menu-assets", .storage_class = "efs", .access_mode = .rwx, .bound_pv = "", .used_pct = 0, .snapshot_age = "-" },
        },
    };
    try testing.expectEqual(@as(usize, 1), pv.unboundCount());
    try testing.expect(pv.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pv.selected);
    try testing.expect(pv.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(@as(?usize, 1), pv.takeSnapshot());
    try testing.expect(pv.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!pv.show_bound_pv);
    try testing.expect(pv.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!pv.show_snapshot_age);
    try testing.expect(pv.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), pv.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    pv.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pv, "");
    try expectRender(testing.allocator, 1, 1, PvcVolumeList{}, "N");
}
