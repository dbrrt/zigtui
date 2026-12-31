//! `RbacMatrix`: roles-by-permissions access grid (`read`, `write`, `delete`,
//! `admin`) marking direct (`✓`), inherited (`~`), and denied (`·`) grants.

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

pub const GrantOrigin = enum {
    none,
    direct,
    inherited,
};

pub const RbacRoleRow = struct {
    role_name: []const u8,
    scope: []const u8 = "prod",
    read: GrantOrigin = .direct,
    write: GrantOrigin = .none,
    delete: GrantOrigin = .none,
    admin: GrantOrigin = .none,
};

pub const RbacMatrix = struct {
    title: []const u8 = "RBAC Matrix (R│W│D│A)",
    roles: []const RbacRoleRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_scopes: bool = true,
    show_legend: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No RBAC roles defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    direct_success_style: Style = Style.default.withFg(.green).withBold(),
    inherited_info_style: Style = Style.default.withFg(.cyan),
    admin_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn grantCell(g: GrantOrigin) []const u8 {
        return switch (g) {
            .none => " · ",
            .direct => " ✓ ",
            .inherited => " ~ ",
        };
    }

    pub fn adminRoleCount(self: RbacMatrix) usize {
        var count: usize = 0;
        for (self.roles) |rl| {
            if (rl.admin != .none) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *RbacMatrix) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *RbacMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_scopes = !self.show_scopes;
            return true;
        }
        if (key.matches('g', .{})) {
            self.show_legend = !self.show_legend;
            return true;
        }
        const n = self.roles.len;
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
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RbacMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.roles.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RbacMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.roles.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const dir_st = self.direct_success_style.over(self.style);
        const inh_st = self.inherited_info_style.over(self.style);
        const adm_st = self.admin_danger_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_legend) {
                hdr = rows.right(hdr, " ✓dir ~inh ·none", 6, meta, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rl = self.roles[idx];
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
            rem = rows.right(
                rem,
                grantCell(rl.admin),
                4,
                if (rl.admin != .none) adm_st else meta,
                buf,
            );
            rem = rows.right(rem, "│", 4, meta, buf);
            rem = rows.right(
                rem,
                grantCell(rl.delete),
                4,
                switch (rl.delete) {
                    .direct => adm_st,
                    .inherited => inh_st,
                    .none => meta,
                },
                buf,
            );
            rem = rows.right(rem, "│", 4, meta, buf);
            rem = rows.right(
                rem,
                grantCell(rl.write),
                4,
                switch (rl.write) {
                    .direct => dir_st,
                    .inherited => inh_st,
                    .none => meta,
                },
                buf,
            );
            rem = rows.right(rem, "│", 4, meta, buf);
            rem = rows.right(
                rem,
                grantCell(rl.read),
                4,
                switch (rl.read) {
                    .direct => dir_st,
                    .inherited => inh_st,
                    .none => meta,
                },
                buf,
            );
            if (self.show_scopes) {
                rem = rows.rightFmt(rem, 4, " [{s}] ", .{rl.scope}, inh_st, buf);
            }
            rows.cut(
                rem,
                rl.role_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rbac matrix counts admin roles and toggles scopes and legend" {
    var rm: RbacMatrix = .{
        .roles = &.{
            .{ .role_name = "sre-breakglass", .scope = "global", .read = .inherited, .write = .direct, .delete = .direct, .admin = .direct },
            .{ .role_name = "kitchen-ro", .scope = "eu-prod", .read = .direct },
        },
    };
    try testing.expectEqual(@as(usize, 1), rm.adminRoleCount());
    try testing.expect(rm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rm.selected);
    try testing.expect(rm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rm.takeInspect());
    try testing.expect(rm.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!rm.show_scopes);
    try testing.expect(rm.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!rm.show_legend);
    try testing.expect(rm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rm, "");
    try expectRender(testing.allocator, 1, 1, RbacMatrix{}, "N");
}
