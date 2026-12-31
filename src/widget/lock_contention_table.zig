//! `LockContentionTable`: mutex, rwlock, and spinlock contention table ranking
//! wait time, acquisition count, max hold duration, and top waiter thread.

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

pub const LockKind = enum {
    mutex,
    rwlock,
    spinlock,
};

pub const LockContentionRow = struct {
    lock_name: []const u8,
    kind: LockKind = .mutex,
    wait_ms: u32 = 0,
    acquisitions: u32 = 0,
    max_hold_us: u32 = 0,
    top_waiter: []const u8 = "",
};

pub const LockContentionTable = struct {
    title: []const u8 = "Lock Contention",
    locks: []const LockContentionRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_waiters: bool = true,
    show_hold_max: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lock contention sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_danger_style: Style = Style.default.withFg(.red).withBold(),
    med_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    low_success_style: Style = Style.default.withFg(.green),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: LockKind) []const u8 {
        return switch (k) {
            .mutex => "[MTX] ",
            .rwlock => "[RWL] ",
            .spinlock => "[SPN] ",
        };
    }

    pub fn totalWaitMs(self: LockContentionTable) u64 {
        var sum: u64 = 0;
        for (self.locks) |lk| {
            sum +|= lk.wait_ms;
        }
        return sum;
    }

    pub fn takeInspect(self: *LockContentionTable) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *LockContentionTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('w', .{})) {
            self.show_waiters = !self.show_waiters;
            return true;
        }
        if (key.matches('h', .{})) {
            self.show_hold_max = !self.show_hold_max;
            return true;
        }
        const n = self.locks.len;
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
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LockContentionTable, event: MouseEvent, area: Rect) bool {
        const n = self.locks.len;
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

    pub fn render(self: LockContentionTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.locks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hi_st = self.high_danger_style.over(self.style);
        const md_st = self.med_warning_style.over(self.style);
        const lo_st = self.low_success_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const tot_ms = self.totalWaitMs();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}ms wait · {d} locks",
                .{ tot_ms, n },
                if (tot_ms >= 100) hi_st else lo_st,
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
            const lk = self.locks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const w_st = if (lk.wait_ms >= 100) hi_st else if (lk.wait_ms >= 20) md_st else lo_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_waiters and lk.top_waiter.len > 0) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{lk.top_waiter}, meta, buf);
            }
            if (self.show_hold_max) {
                rem = rows.rightFmt(rem, 6, " pk:{d}us", .{lk.max_hold_us}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d}ms/{d}", .{ lk.wait_ms, lk.acquisitions }, w_st, buf);

            rem = rows.left(rem, kindTag(lk.kind), knd_st, buf);
            rows.cut(
                rem,
                lk.lock_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lock contention table sums wait duration and toggles waiter and hold columns" {
    var lc: LockContentionTable = .{
        .title = "Lock Contention: bistro",
        .locks = &.{
            .{ .lock_name = "ticket_queue_mtx", .kind = .mutex, .wait_ms = 142, .acquisitions = 980, .max_hold_us = 840, .top_waiter = "oven-2" },
            .{ .lock_name = "recipe_lut_rw", .kind = .rwlock, .wait_ms = 12, .acquisitions = 4200, .max_hold_us = 95, .top_waiter = "prep-1" },
        },
    };
    try testing.expectEqual(@as(u64, 154), lc.totalWaitMs());
    try testing.expect(lc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lc.selected);
    try testing.expect(lc.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), lc.takeInspect());
    try testing.expect(lc.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!lc.show_waiters);
    try testing.expect(lc.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!lc.show_hold_max);
    try testing.expect(lc.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), lc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lc, "");
    try expectRender(testing.allocator, 1, 1, LockContentionTable{}, "N");
}
