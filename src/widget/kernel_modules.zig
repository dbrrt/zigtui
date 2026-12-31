//! `KernelModules`: loaded kernel modules (`lsmod` / `kextstat`) table showing
//! resident size `KiB`, live refcount, reverse dependents, and kernel taint flag.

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

pub const KmodTaintKind = enum {
    intree_signed,
    out_of_tree,
    proprietary_unsigned,
};

pub const KernelModuleRow = struct {
    module_name: []const u8,
    size_kib: u32 = 64,
    ref_count: u16 = 1,
    used_by: []const u8 = "-",
    taint: KmodTaintKind = .intree_signed,
};

pub const KernelModules = struct {
    kernel_title: []const u8 = "Kernel Modules: 6.12.8-zui",
    modules: []const KernelModuleRow = &.{},
    selected: usize = 0,
    unload_requested: ?usize = null,
    show_used_by: bool = true,
    show_taint: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No loadable kernel modules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    signed_success_style: Style = Style.default.withFg(.green).withBold(),
    oot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unsigned_danger_style: Style = Style.default.withFg(.red).withBold(),
    size_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn taintBadge(tk: KmodTaintKind) []const u8 {
        return switch (tk) {
            .intree_signed => "✓SIG ",
            .out_of_tree => "~OOT ",
            .proprietary_unsigned => "✕TAINT",
        };
    }

    pub fn taintedCount(self: KernelModules) usize {
        var count: usize = 0;
        for (self.modules) |md| {
            if (md.taint != .intree_signed) count += 1;
        }
        return count;
    }

    pub fn takeUnload(self: *KernelModules) ?usize {
        const req = self.unload_requested;
        self.unload_requested = null;
        return req;
    }

    pub fn handleKey(self: *KernelModules, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('u', .{})) {
            self.show_used_by = !self.show_used_by;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_taint = !self.show_taint;
            return true;
        }
        const n = self.modules.len;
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
            self.unload_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *KernelModules, event: MouseEvent, area: Rect) bool {
        const n = self.modules.len;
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
            if (next == cur) self.unload_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: KernelModules, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.modules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.signed_success_style.over(self.style);
        const oot_st = self.oot_warning_style.over(self.style);
        const bad_st = self.unsigned_danger_style.over(self.style);
        const sz_st = self.size_info_style.over(self.style);
        const taints = self.taintedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} mods | {d} taint",
                .{ n, taints },
                if (taints > 0) oot_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.kernel_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const md = self.modules[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const t_st = switch (md.taint) {
                .intree_signed => ok_st,
                .out_of_tree => oot_st,
                .proprietary_unsigned => bad_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}K ref:{d}", .{ md.size_kib, md.ref_count }, sz_st, buf);
            if (self.show_used_by and md.used_by.len > 0) {
                rem = rows.rightFmt(rem, 6, " <-{s}", .{md.used_by}, meta, buf);
            }
            if (self.show_taint) {
                rem = rows.left(rem, taintBadge(md.taint), t_st, buf);
                rem = rows.left(rem, " ", self.style, buf);
            }

            rows.cut(
                rem,
                md.module_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "kernel modules counts tainted modules and toggles used-by and taint badges" {
    var km: KernelModules = .{
        .modules = &.{
            .{ .module_name = "wireguard", .size_kib = 112, .ref_count = 2, .used_by = "udp_tunnel", .taint = .intree_signed },
            .{ .module_name = "zfs", .size_kib = 4680, .ref_count = 6, .used_by = "spl", .taint = .proprietary_unsigned },
        },
    };
    try testing.expectEqual(@as(usize, 1), km.taintedCount());
    try testing.expect(km.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), km.selected);
    try testing.expect(km.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), km.takeUnload());
    try testing.expect(km.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!km.show_used_by);
    try testing.expect(km.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!km.show_taint);
    try testing.expect(km.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), km.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    km.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, km, "");
    try expectRender(testing.allocator, 1, 1, KernelModules{}, "N");
}
