//! `WorkspacePackages`: monorepo member packages table showing local path,
//! version, private flag, and reverse-dependent count.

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

pub const WorkspaceMember = struct {
    name: []const u8,
    path: []const u8,
    version: []const u8 = "0.1.0",
    private: bool = false,
    rev_deps: u16 = 0,
};

pub const WorkspacePackages = struct {
    title: []const u8 = "Workspace Packages",
    members: []const WorkspaceMember = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_paths: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No workspace members",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pub_success_style: Style = Style.default.withFg(.green).withBold(),
    priv_warning_style: Style = Style.default.withFg(.yellow),
    path_info_style: Style = Style.default.withFg(.cyan),
    dep_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn publishableCount(self: WorkspacePackages) usize {
        var count: usize = 0;
        for (self.members) |m| {
            if (!m.private) count += 1;
        }
        return count;
    }

    pub fn takeOpen(self: *WorkspacePackages) ?usize {
        const o = self.open_requested;
        self.open_requested = null;
        return o;
    }

    pub fn handleKey(self: *WorkspacePackages, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_paths = !self.show_paths;
            return true;
        }
        const n = self.members.len;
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
        if (key.is(.enter) or key.matches('o', .{})) {
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WorkspacePackages, event: MouseEvent, area: Rect) bool {
        const n = self.members.len;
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
            if (next == cur) self.open_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WorkspacePackages, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.members.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pub_st = self.pub_success_style.over(self.style);
        const prv_st = self.priv_warning_style.over(self.style);
        const pth_st = self.path_info_style.over(self.style);
        const dep_st = self.dep_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} public",
                .{ self.publishableCount(), n },
                pub_st,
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
            const m = self.members[idx];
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
            rem = rows.rightFmt(rem, 4, " {d:>2} rdeps", .{m.rev_deps}, dep_st, buf);

            rem = rows.left(
                rem,
                if (m.private) "[priv] " else "[pub ] ",
                if (m.private) prv_st else pub_st,
                buf,
            );

            var nbuf: [24]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<12} ", .{m.name}) catch m.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            var vbuf: [16]u8 = undefined;
            const vtxt = std.fmt.bufPrint(&vbuf, "v{s} ", .{m.version}) catch "";
            rem = rows.left(rem, vtxt, meta, buf);

            if (self.show_paths) {
                rows.cut(rem, m.path, pth_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "workspace packages counts publishable members and opens selected package" {
    var wp: WorkspacePackages = .{
        .members = &.{
            .{ .name = "pantry-core", .path = "crates/core", .version = "1.2.0", .rev_deps = 8 },
            .{ .name = "bistro-cli", .path = "apps/bistro", .version = "0.4.0", .private = true, .rev_deps = 0 },
        },
    };
    try testing.expectEqual(@as(usize, 1), wp.publishableCount());
    try testing.expect(wp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wp.selected);
    try testing.expect(wp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wp.takeOpen());
    try testing.expect(wp.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!wp.show_paths);
    try testing.expect(wp.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wp, "");
    try expectRender(testing.allocator, 1, 1, WorkspacePackages{}, "N");
}
