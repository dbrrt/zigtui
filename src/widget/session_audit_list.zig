//! `SessionAuditList`: interactive bastion/kubectl/psql sessions table with
//! user, target host, command count, duration, recording flag, and terminate key.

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

pub const AuditSessionRow = struct {
    user: []const u8,
    target_host: []const u8,
    protocol: []const u8 = "ssh",
    command_count: u16 = 4,
    duration_label: []const u8 = "11m",
    privileged: bool = false,
};

pub const SessionAuditList = struct {
    title: []const u8 = "Live Bastion & Kubectl Sessions",
    sessions: []const AuditSessionRow = &.{},
    selected: usize = 0,
    terminate_requested: ?usize = null,
    show_command_counts: bool = true,
    show_protocols: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active interactive sessions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green),
    priv_danger_style: Style = Style.default.withFg(.red).withBold(),
    proto_info_style: Style = Style.default.withFg(.cyan),
    cmd_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn privilegedCount(self: SessionAuditList) usize {
        var count: usize = 0;
        for (self.sessions) |ss| {
            if (ss.privileged) count += 1;
        }
        return count;
    }

    pub fn takeTerminate(self: *SessionAuditList) ?usize {
        const t = self.terminate_requested;
        self.terminate_requested = null;
        return t;
    }

    pub fn handleKey(self: *SessionAuditList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_command_counts = !self.show_command_counts;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_protocols = !self.show_protocols;
            return true;
        }
        const n = self.sessions.len;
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
        if (key.is(.enter) or key.matches('x', .{})) {
            self.terminate_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SessionAuditList, event: MouseEvent, area: Rect) bool {
        const n = self.sessions.len;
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
            if (next == cur) self.terminate_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SessionAuditList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.sessions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const nrm_st = self.normal_success_style.over(self.style);
        const prv_st = self.priv_danger_style.over(self.style);
        const prt_st = self.proto_info_style.over(self.style);
        const cmd_st = self.cmd_warning_style.over(self.style);
        const privs = self.privilegedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} live · {d} root",
                .{ n, privs },
                if (privs > 0) prv_st else nrm_st,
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
            const ss = self.sessions[idx];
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
            rem = rows.rightFmt(rem, 6, " {s}", .{ss.duration_label}, meta, buf);
            if (self.show_command_counts) {
                rem = rows.rightFmt(rem, 6, " {d}cmd", .{ss.command_count}, cmd_st, buf);
            }
            if (self.show_protocols) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{ss.protocol}, prt_st, buf);
            }

            rem = rows.left(
                rem,
                if (ss.privileged) "[!ROOT] " else "[●REC]  ",
                if (ss.privileged) prv_st else nrm_st,
                buf,
            );
            var hbuf: [56]u8 = undefined;
            const htxt = std.fmt.bufPrint(&hbuf, "{s}@{s}", .{ ss.user, ss.target_host }) catch ss.user;
            rows.cut(
                rem,
                htxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "session audit list counts privileged sessions and requests session termination" {
    var sa: SessionAuditList = .{
        .sessions = &.{
            .{ .user = "kenji", .target_host = "pg-recipes-0", .protocol = "psql", .command_count = 14, .duration_label = "18m", .privileged = true },
            .{ .user = "sara", .target_host = "pod/order-api-7f", .protocol = "k8s", .command_count = 3, .duration_label = "4m", .privileged = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), sa.privilegedCount());
    try testing.expect(sa.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sa.selected);
    try testing.expect(sa.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(@as(?usize, 1), sa.takeTerminate());
    try testing.expect(sa.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!sa.show_command_counts);
    try testing.expect(sa.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!sa.show_protocols);
    try testing.expect(sa.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sa.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sa.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sa, "");
    try expectRender(testing.allocator, 1, 1, SessionAuditList{}, "N");
}
