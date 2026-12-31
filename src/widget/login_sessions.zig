//! `LoginSessions`: active `TTY`, `SSH`, and graphical user sessions
//! (`loginctl`/`who`) displaying seat/remote host, idle duration, and lock state.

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

pub const LoginSessionKind = enum {
    tty,
    ssh,
    wayland_x11,
};

pub const LoginSessionRow = struct {
    session_id: []const u8,
    user_name: []const u8,
    kind: LoginSessionKind = .ssh,
    seat_or_host: []const u8 = "",
    idle_note: []const u8 = "0m",
    locked: bool = false,
};

pub const LoginSessions = struct {
    title: []const u8 = "Active Login Sessions (loginctl)",
    sessions: []const LoginSessionRow = &.{},
    selected: usize = 0,
    lock_or_kill_requested: ?usize = null,
    show_remote: bool = true,
    show_idle: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active user sessions logged",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    locked_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ssh_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: LoginSessionKind) []const u8 {
        return switch (k) {
            .tty => "TTY",
            .ssh => "SSH",
            .wayland_x11 => "GUI",
        };
    }

    pub fn sshCount(self: LoginSessions) usize {
        var count: usize = 0;
        for (self.sessions) |s| {
            if (s.kind == .ssh) count += 1;
        }
        return count;
    }

    pub fn takeSessionAction(self: *LoginSessions) ?usize {
        const req = self.lock_or_kill_requested;
        self.lock_or_kill_requested = null;
        return req;
    }

    pub fn handleKey(self: *LoginSessions, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_remote = !self.show_remote;
            return true;
        }
        if (key.matches('i', .{})) {
            self.show_idle = !self.show_idle;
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
        if (key.is(.enter) or key.matches('l', .{})) {
            self.lock_or_kill_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LoginSessions, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.lock_or_kill_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LoginSessions, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.sessions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const lck_st = self.locked_warning_style.over(self.style);
        const ssh_st = self.ssh_info_style.over(self.style);
        const rem_ssh = self.sshCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} active ({d} ssh)",
                .{ n, rem_ssh },
                if (rem_ssh > 0) ssh_st else act_st,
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
            const s = self.sessions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = if (s.kind == .ssh) ssh_st else act_st;
            const st_st = if (s.locked) lck_st else act_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " [{s}]", .{if (s.locked) "LOCK" else "OPEN"}, st_st, buf);

            if (self.show_idle and s.idle_note.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{s.idle_note}, meta, buf);
            }

            if (self.show_remote and s.seat_or_host.len > 0) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{s.seat_or_host}, k_st, buf);
            }

            rem = rows.left(rem, kindTag(s.kind), k_st, buf);
            rem = rows.left(rem, " ", meta, buf);
            rem = rows.left(rem, s.session_id, meta, buf);
            rem = rows.left(rem, " ", meta, buf);

            rows.cut(
                rem,
                s.user_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "login sessions counts ssh sessions and toggles remote host and idle" {
    var ls: LoginSessions = .{
        .sessions = &.{
            .{ .session_id = "c2", .user_name = "chef", .kind = .wayland_x11, .seat_or_host = "seat0", .idle_note = "0m" },
            .{ .session_id = "c9", .user_name = "ops", .kind = .ssh, .seat_or_host = "10.0.4.12", .idle_note = "14m", .locked = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), ls.sshCount());
    try testing.expect(ls.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ls.selected);
    try testing.expect(ls.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ls.takeSessionAction());
    try testing.expect(ls.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!ls.show_remote);
    try testing.expect(ls.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!ls.show_idle);
    try testing.expect(ls.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ls.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ls.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ls, "");
    try expectRender(testing.allocator, 1, 1, LoginSessions{}, "N");
}
