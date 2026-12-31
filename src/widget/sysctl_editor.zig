//! `SysctlEditor`: hierarchical kernel parameter browser (`net.*`, `vm.*`,
//! `fs.*`, `kernel.*`) marking runtime values modified from compiled defaults.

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

pub const SysctlTunableRow = struct {
    oid_key: []const u8,
    current_value: []const u8,
    default_value: []const u8 = "",
    modified: bool = false,
    persisted_conf: bool = true,
};

pub const SysctlEditor = struct {
    title: []const u8 = "sysctl: /etc/sysctl.d/99-bistro.conf",
    tunables: []const SysctlTunableRow = &.{},
    selected: usize = 0,
    apply_requested: ?usize = null,
    show_defaults: bool = true,
    show_persist_flag: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No sysctl kernel parameters",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    default_success_style: Style = Style.default.withFg(.green),
    modified_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    volatile_danger_style: Style = Style.default.withFg(.red).withBold(),
    value_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modifiedCount(self: SysctlEditor) usize {
        var count: usize = 0;
        for (self.tunables) |tn| {
            if (tn.modified) count += 1;
        }
        return count;
    }

    pub fn takeApply(self: *SysctlEditor) ?usize {
        const req = self.apply_requested;
        self.apply_requested = null;
        return req;
    }

    pub fn handleKey(self: *SysctlEditor, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_defaults = !self.show_defaults;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_persist_flag = !self.show_persist_flag;
            return true;
        }
        const n = self.tunables.len;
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
            self.apply_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SysctlEditor, event: MouseEvent, area: Rect) bool {
        const n = self.tunables.len;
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
            if (next == cur) self.apply_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SysctlEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tunables.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.default_success_style.over(self.style);
        const mod_st = self.modified_warning_style.over(self.style);
        const vol_st = self.volatile_danger_style.over(self.style);
        const val_st = self.value_info_style.over(self.style);
        const mods = self.modifiedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} keys | {d} mod",
                .{ n, mods },
                if (mods > 0) mod_st else ok_st,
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
            const tn = self.tunables[idx];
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
            if (self.show_persist_flag) {
                rem = rows.right(
                    rem,
                    if (tn.persisted_conf) " [conf]" else " [live]",
                    6,
                    if (tn.modified and !tn.persisted_conf) vol_st else meta,
                    buf,
                );
            }
            if (self.show_defaults and tn.modified and tn.default_value.len > 0) {
                rem = rows.rightFmt(rem, 6, " (def:{s})", .{tn.default_value}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " ={s}", .{tn.current_value}, if (tn.modified) mod_st else val_st, buf);

            rem = rows.left(
                rem,
                if (tn.modified) "* " else "• ",
                if (tn.modified) mod_st else ok_st,
                buf,
            );

            rows.cut(
                rem,
                tn.oid_key,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sysctl editor counts modified tunables and toggles defaults and persist tags" {
    var se: SysctlEditor = .{
        .tunables = &.{
            .{ .oid_key = "net.ipv4.tcp_congestion_control", .current_value = "bbr", .default_value = "cubic", .modified = true, .persisted_conf = true },
            .{ .oid_key = "vm.swappiness", .current_value = "60", .default_value = "60", .modified = false, .persisted_conf = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), se.modifiedCount());
    try testing.expect(se.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), se.selected);
    try testing.expect(se.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), se.takeApply());
    try testing.expect(se.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!se.show_defaults);
    try testing.expect(se.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!se.show_persist_flag);
    try testing.expect(se.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), se.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    se.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, se, "");
    try expectRender(testing.allocator, 1, 1, SysctlEditor{}, "N");
}
