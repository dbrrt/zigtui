//! `DeadlockGraph`: wait-for transaction cycle viewer showing blocked PIDs,
//! held lock modes, chosen deadlock victim marker, and SQL snippets.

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

pub const DeadlockEdgeRow = struct {
    waiter_pid: u32,
    blocker_pid: u32,
    lock_mode: []const u8 = "RowExclusive",
    target_rel: []const u8 = "orders",
    sql_snippet: []const u8,
    is_victim: bool = false,
};

pub const DeadlockGraph = struct {
    cycle_title: []const u8 = "Deadlock Cycle #14 (pg-recipes)",
    detected_age: []const u8 = "1.2s ago",
    edges: []const DeadlockEdgeRow = &.{},
    selected: usize = 0,
    kill_requested: ?usize = null,
    show_lock_modes: bool = true,
    show_sql: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No deadlock wait-for cycles",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    victim_danger_style: Style = Style.default.withFg(.red).withBold(),
    wait_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pid_info_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn victimPid(self: DeadlockGraph) ?u32 {
        for (self.edges) |ed| {
            if (ed.is_victim) return ed.waiter_pid;
        }
        return null;
    }

    pub fn takeKill(self: *DeadlockGraph) ?usize {
        const k = self.kill_requested;
        self.kill_requested = null;
        return k;
    }

    pub fn handleKey(self: *DeadlockGraph, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_lock_modes = !self.show_lock_modes;
            return true;
        }
        if (key.matches('q', .{})) {
            self.show_sql = !self.show_sql;
            return true;
        }
        const n = self.edges.len;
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
            self.kill_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DeadlockGraph, event: MouseEvent, area: Rect) bool {
        const n = self.edges.len;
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
            if (next == cur) self.kill_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DeadlockGraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.edges.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const vic_st = self.victim_danger_style.over(self.style);
        const wt_st = self.wait_warning_style.over(self.style);
        const pid_st = self.pid_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.victimPid()) |vp| {
                hdr = rows.rightFmt(hdr, 6, "victim:{d} ({s})", .{ vp, self.detected_age }, vic_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d} hops ({s})", .{ n, self.detected_age }, wt_st, buf);
            }
            rows.cut(hdr, self.cycle_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ed = self.edges[idx];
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
            if (self.show_lock_modes) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{ed.lock_mode}, meta, buf);
            }

            rem = rows.left(
                rem,
                if (ed.is_victim) "[✕VICTIM] " else "[!WAITS]  ",
                if (ed.is_victim) vic_st else wt_st,
                buf,
            );
            var pbuf: [32]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "{d}▸{d} ", .{ ed.waiter_pid, ed.blocker_pid }) catch "";
            rem = rows.left(rem, ptxt, pid_st, buf);

            rows.cut(
                rem,
                if (self.show_sql) ed.sql_snippet else ed.target_rel,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "deadlock graph identifies victim pid and toggles sql and lock modes" {
    var dg: DeadlockGraph = .{
        .edges = &.{
            .{ .waiter_pid = 4812, .blocker_pid = 4905, .lock_mode = "ShareLock", .target_rel = "stock", .sql_snippet = "UPDATE stock SET qty=qty-1" },
            .{ .waiter_pid = 4905, .blocker_pid = 4812, .lock_mode = "RowExcl", .target_rel = "orders", .sql_snippet = "UPDATE orders SET paid=true", .is_victim = true },
        },
    };
    try testing.expectEqual(@as(?u32, 4905), dg.victimPid());
    try testing.expect(dg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dg.selected);
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(@as(?usize, 1), dg.takeKill());
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!dg.show_lock_modes);
    try testing.expect(dg.handleKey(.{ .code = .{ .char = 'q' } }));
    try testing.expect(!dg.show_sql);
    try testing.expect(dg.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dg, "");
    try expectRender(testing.allocator, 1, 1, DeadlockGraph{}, "N");
}
