//! `TransactionBar`: interactive SQL session banner displaying `BEGIN`,
//! `COMMIT`, `ROLLBACK`, and `SAVEPOINT` controls, isolation level, and dirty row count.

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

pub const SqlIsolationLevel = enum {
    read_committed,
    repeatable_read,
    serializable,
    read_uncommitted,
};

pub const SqlSessionTxState = enum {
    autocommit_idle,
    in_transaction,
    failed_aborted,
};

pub const TxControlAction = enum {
    begin_tx,
    commit_tx,
    rollback_tx,
    savepoint_tx,
};

pub const TransactionBar = struct {
    session_label: []const u8 = "pg://bistro-prod/orders",
    xid_label: []const u8 = "xid:984120",
    tx_state: SqlSessionTxState = .in_transaction,
    isolation: SqlIsolationLevel = .repeatable_read,
    dirty_rows: u32 = 14,
    open_seconds: u32 = 9,
    selected: usize = 1,
    action_requested: ?TxControlAction = null,
    show_isolation: bool = true,
    show_dirty_stats: bool = true,
    show_controls: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    commit_success_style: Style = Style.default.withFg(.green).withBold(),
    open_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    abort_danger_style: Style = Style.default.withFg(.red).withBold(),
    iso_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const actions = [_]TxControlAction{
        .begin_tx,
        .commit_tx,
        .rollback_tx,
        .savepoint_tx,
    };

    pub fn isolationBadge(lvl: SqlIsolationLevel) []const u8 {
        return switch (lvl) {
            .read_committed => "READ-COMMITTED",
            .repeatable_read => "REPEATABLE-READ",
            .serializable => "SERIALIZABLE",
            .read_uncommitted => "READ-UNCOMMITTED",
        };
    }

    pub fn actionLabel(act: TxControlAction) []const u8 {
        return switch (act) {
            .begin_tx => "BEGIN",
            .commit_tx => "COMMIT",
            .rollback_tx => "ROLLBACK",
            .savepoint_tx => "SAVEPT",
        };
    }

    pub fn takeAction(self: *TransactionBar) ?TxControlAction {
        const req = self.action_requested;
        self.action_requested = null;
        return req;
    }

    pub fn handleKey(self: *TransactionBar, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_isolation = !self.show_isolation;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_dirty_stats = !self.show_dirty_stats;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_controls = !self.show_controls;
            return true;
        }
        const cur: usize = @min(self.selected, actions.len - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, actions.len - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.action_requested = actions[cur];
            return true;
        }
        if (key.matches('c', .{})) {
            self.selected = 1;
            self.action_requested = .commit_tx;
            return true;
        }
        if (key.matches('r', .{})) {
            self.selected = 2;
            self.action_requested = .rollback_tx;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TransactionBar, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, actions.len - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, actions.len - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const quarter: u16 = @max(@as(u16, 1), area.width / 4);
            const rel_x: u16 = event.col -| area.x;
            const idx: usize = @min(@as(usize, rel_x / quarter), actions.len - 1);
            self.selected = idx;
            self.action_requested = actions[idx];
            return true;
        }
        return false;
    }

    pub fn render(self: TransactionBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const cmt_st = self.commit_success_style.over(self.style);
        const opn_st = self.open_warning_style.over(self.style);
        const abt_st = self.abort_danger_style.over(self.style);
        const iso_st = self.iso_info_style.over(self.style);
        const meta = self.meta_style.over(self.style);
        const sel_idx: usize = @min(self.selected, actions.len - 1);

        var r0 = rows.rowRect(area, 0);
        if (self.show_isolation) {
            r0 = rows.rightFmt(r0, 6, " [{s}]", .{isolationBadge(self.isolation)}, iso_st, buf);
        }
        r0 = rows.left(
            r0,
            if (self.focused) "◆ " else "  ",
            if (self.focused) self.selected_style.over(self.style) else meta,
            buf,
        );
        const state_txt = switch (self.tx_state) {
            .autocommit_idle => "[✓IDLE] ",
            .in_transaction => "[■TX]   ",
            .failed_aborted => "[✕ERR]  ",
        };
        const state_st = switch (self.tx_state) {
            .autocommit_idle => cmt_st,
            .in_transaction => opn_st,
            .failed_aborted => abt_st,
        };
        r0 = rows.left(r0, state_txt, state_st, buf);
        rows.cut(r0, self.session_label, self.header_style.over(self.style), buf);

        var next_row: u16 = 1;
        if (next_row < area.height and self.show_dirty_stats) {
            var r1 = rows.rowRect(area, next_row);
            next_row += 1;
            r1 = rows.rightFmt(r1, 6, " open:{d}s", .{self.open_seconds}, meta, buf);
            var dbuf: [64]u8 = undefined;
            const dtxt = std.fmt.bufPrint(
                &dbuf,
                "  {s} | dirty: {d} rows",
                .{ self.xid_label, self.dirty_rows },
            ) catch self.xid_label;
            rows.cut(
                r1,
                dtxt,
                if (self.dirty_rows > 0) opn_st else self.label_style.over(self.style),
                buf,
            );
        }

        if (next_row < area.height and self.show_controls) {
            var r2 = rows.rowRect(area, next_row);
            r2 = rows.left(r2, "  ", self.style, buf);
            for (actions, 0..) |act, idx| {
                const is_sel = (idx == sel_idx);
                var bbuf: [20]u8 = undefined;
                const marker: []const u8 = if (is_sel and self.focused) "▸" else if (is_sel) "*" else " ";
                const btxt = std.fmt.bufPrint(&bbuf, "{s}[{s}] ", .{ marker, actionLabel(act) }) catch "";
                const bst = if (is_sel and self.focused)
                    self.selected_style.over(self.style)
                else switch (act) {
                    .begin_tx => iso_st,
                    .commit_tx => cmt_st,
                    .rollback_tx => abt_st,
                    .savepoint_tx => meta,
                };
                r2 = rows.left(r2, btxt, bst, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "transaction bar navigates session actions and toggles isolation and dirty stats" {
    var tb: TransactionBar = .{};
    try testing.expect(tb.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 2), tb.selected);
    try testing.expect(tb.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?TxControlAction, .rollback_tx), tb.takeAction());
    try testing.expect(tb.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expectEqual(@as(?TxControlAction, .commit_tx), tb.takeAction());
    try testing.expect(tb.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!tb.show_isolation);
    try testing.expect(tb.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!tb.show_dirty_stats);
    try testing.expect(tb.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!tb.show_controls);
    try testing.expect(tb.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, .init(0, 0, 56, 3)));
    try testing.expectEqual(@as(?TxControlAction, .begin_tx), tb.takeAction());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 3));
    defer buf.deinit();
    tb.render(.init(0, 0, 56, 3), &buf);
    try expectRender(testing.allocator, 0, 0, tb, "");
    try expectRender(testing.allocator, 1, 1, TransactionBar{}, "◆");
}
