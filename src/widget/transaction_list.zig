//! `TransactionList`: active database transactions table sorted by age, `xid`
//! wraparound horizon, session state (`active` / `idle in tx`), and cancel key.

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

pub const DbTxState = enum {
    active,
    idle_in_tx,
    waiting_lock,
};

pub const ActiveTxRow = struct {
    pid: u32,
    app_name: []const u8,
    age_secs: u32 = 4,
    xid_age_m: u16 = 12,
    state: DbTxState = .active,
    query_head: []const u8 = "SELECT 1",
};

pub const TransactionList = struct {
    title: []const u8 = "Active Transactions (pg_stat_activity)",
    wrap_warn_m: u16 = 200,
    transactions: []const ActiveTxRow = &.{},
    selected: usize = 0,
    cancel_requested: ?usize = null,
    show_xid_age: bool = true,
    show_app_names: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No open database transactions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    idle_tx_danger_style: Style = Style.default.withFg(.red).withBold(),
    wait_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pid_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn idleInTxCount(self: TransactionList) usize {
        var count: usize = 0;
        for (self.transactions) |tx| {
            if (tx.state == .idle_in_tx) count += 1;
        }
        return count;
    }

    pub fn takeCancel(self: *TransactionList) ?usize {
        const c = self.cancel_requested;
        self.cancel_requested = null;
        return c;
    }

    pub fn handleKey(self: *TransactionList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('w', .{})) {
            self.show_xid_age = !self.show_xid_age;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_app_names = !self.show_app_names;
            return true;
        }
        const n = self.transactions.len;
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
            self.cancel_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TransactionList, event: MouseEvent, area: Rect) bool {
        const n = self.transactions.len;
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
            if (next == cur) self.cancel_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TransactionList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.transactions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const idl_st = self.idle_tx_danger_style.over(self.style);
        const wt_st = self.wait_warning_style.over(self.style);
        const pid_st = self.pid_info_style.over(self.style);
        const idles = self.idleInTxCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} tx · {d} idle-in-tx",
                .{ n, idles },
                if (idles > 0) idl_st else act_st,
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
            const tx = self.transactions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (tx.state) {
                .active => act_st,
                .idle_in_tx => idl_st,
                .waiting_lock => wt_st,
            };
            const s_tag = switch (tx.state) {
                .active => "[RUN]  ",
                .idle_in_tx => "[IDLE!]",
                .waiting_lock => "[LOCK] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}s", .{tx.age_secs}, s_st, buf);
            if (self.show_xid_age) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " xid:{d}M",
                    .{tx.xid_age_m},
                    if (tx.xid_age_m >= self.wrap_warn_m) idl_st else meta,
                    buf,
                );
            }
            if (self.show_app_names) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{tx.app_name}, meta, buf);
            }

            rem = rows.left(rem, s_tag, s_st, buf);
            var pbuf: [16]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, " #{d} ", .{tx.pid}) catch " ";
            rem = rows.left(rem, ptxt, pid_st, buf);
            rows.cut(
                rem,
                tx.query_head,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "transaction list counts idle in tx sessions and requests cancel" {
    var tl: TransactionList = .{
        .transactions = &.{
            .{ .pid = 7104, .app_name = "order-api", .age_secs = 285, .xid_age_m = 240, .state = .idle_in_tx, .query_head = "BEGIN; UPDATE orders" },
            .{ .pid = 7291, .app_name = "kds-sync", .age_secs = 1, .xid_age_m = 8, .state = .active, .query_head = "SELECT * FROM tickets" },
        },
    };
    try testing.expectEqual(@as(usize, 1), tl.idleInTxCount());
    try testing.expect(tl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tl.selected);
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(@as(?usize, 1), tl.takeCancel());
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!tl.show_xid_age);
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!tl.show_app_names);
    try testing.expect(tl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), tl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    tl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, tl, "");
    try expectRender(testing.allocator, 1, 1, TransactionList{}, "N");
}
