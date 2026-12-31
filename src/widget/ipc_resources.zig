//! `IpcResources`: SysV / POSIX shared memory, message queues, semaphores, and
//! Unix domain sockets table (`ipcs` / `ss -x`) with owner PID, perms, and bytes.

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

pub const IpcKind = enum {
    shm_segment,
    msg_queue,
    sem_array,
    unix_socket,
};

pub const IpcResourceRow = struct {
    kind: IpcKind = .shm_segment,
    key_or_path: []const u8,
    owner_pid: u32 = 1,
    perms_octal: []const u8 = "0600",
    size_kib: u32 = 0,
    orphaned: bool = false,
};

pub const IpcResources = struct {
    title: []const u8 = "IPC & Unix Sockets (ipcs + ss -x)",
    items: []const IpcResourceRow = &.{},
    selected: usize = 0,
    remove_requested: ?usize = null,
    show_perms: bool = true,
    show_pids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active IPC resources",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green),
    orphan_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    size_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: IpcKind) []const u8 {
        return switch (k) {
            .shm_segment => "SHM ",
            .msg_queue => "MSGQ",
            .sem_array => "SEM ",
            .unix_socket => "UNIX",
        };
    }

    pub fn orphanCount(self: IpcResources) usize {
        var count: usize = 0;
        for (self.items) |it| {
            if (it.orphaned) count += 1;
        }
        return count;
    }

    pub fn takeRemove(self: *IpcResources) ?usize {
        const req = self.remove_requested;
        self.remove_requested = null;
        return req;
    }

    pub fn handleKey(self: *IpcResources, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_perms = !self.show_perms;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_pids = !self.show_pids;
            return true;
        }
        const n = self.items.len;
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
            self.remove_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IpcResources, event: MouseEvent, area: Rect) bool {
        const n = self.items.len;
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
            if (next == cur) self.remove_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IpcResources, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.items.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.live_success_style.over(self.style);
        const orp_st = self.orphan_danger_style.over(self.style);
        const knd_st = self.kind_accent_style.over(self.style);
        const sz_st = self.size_info_style.over(self.style);
        const orphans = self.orphanCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} ipc | {d} orphan",
                .{ n, orphans },
                if (orphans > 0) orp_st else ok_st,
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
            const it = self.items[idx];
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
            rem = rows.rightFmt(rem, 6, " {d}K", .{it.size_kib}, sz_st, buf);
            if (self.show_perms and it.perms_octal.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{it.perms_octal}, meta, buf);
            }
            if (self.show_pids) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " pid:{d}",
                    .{it.owner_pid},
                    if (it.orphaned) orp_st else meta,
                    buf,
                );
            }

            rem = rows.left(rem, kindBadge(it.kind), knd_st, buf);
            rem = rows.left(
                rem,
                if (it.orphaned) " ✕" else " ",
                if (it.orphaned) orp_st else self.style,
                buf,
            );

            rows.cut(
                rem,
                it.key_or_path,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (it.orphaned)
                    orp_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ipc resources counts orphaned segments and toggles perms and pids" {
    var ipc: IpcResources = .{
        .items = &.{
            .{ .kind = .shm_segment, .key_or_path = "pg_shared_buffers", .owner_pid = 1842, .perms_octal = "0600", .size_kib = 262144 },
            .{ .kind = .unix_socket, .key_or_path = "/run/bistro/kds.sock", .owner_pid = 0, .perms_octal = "0660", .size_kib = 64, .orphaned = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), ipc.orphanCount());
    try testing.expect(ipc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ipc.selected);
    try testing.expect(ipc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ipc.takeRemove());
    try testing.expect(ipc.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!ipc.show_perms);
    try testing.expect(ipc.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!ipc.show_pids);
    try testing.expect(ipc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ipc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ipc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ipc, "");
    try expectRender(testing.allocator, 1, 1, IpcResources{}, "N");
}
