//! `ReplicationSlots`: logical and physical replication slots table tracking
//! active flag, retained WAL megabytes, confirmed flush LSN, and drop guard.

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

pub const ReplicationSlotKind = enum {
    physical,
    logical,
};

pub const ReplicationSlotRow = struct {
    slot_name: []const u8,
    kind: ReplicationSlotKind = .logical,
    active: bool = true,
    retained_wal_mb: u32 = 64,
    flush_lsn: []const u8 = "0/9F4B00",
};

pub const ReplicationSlots = struct {
    title: []const u8 = "Replication Slots",
    warn_retained_mb: u32 = 1024,
    slots: []const ReplicationSlotRow = &.{},
    selected: usize = 0,
    drop_requested: ?usize = null,
    show_lsn: bool = true,
    show_kinds: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No replication slots configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    bloat_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    inactive_danger_style: Style = Style.default.withFg(.red).withBold(),
    lsn_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn inactiveCount(self: ReplicationSlots) usize {
        var count: usize = 0;
        for (self.slots) |sl| {
            if (!sl.active) count += 1;
        }
        return count;
    }

    pub fn totalRetainedWalMb(self: ReplicationSlots) u64 {
        var sum: u64 = 0;
        for (self.slots) |sl| sum +|= sl.retained_wal_mb;
        return sum;
    }

    pub fn takeDrop(self: *ReplicationSlots) ?usize {
        const d = self.drop_requested;
        self.drop_requested = null;
        return d;
    }

    pub fn handleKey(self: *ReplicationSlots, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_lsn = !self.show_lsn;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_kinds = !self.show_kinds;
            return true;
        }
        const n = self.slots.len;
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
        if (key.is(.enter) or key.matches('d', .{})) {
            self.drop_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ReplicationSlots, event: MouseEvent, area: Rect) bool {
        const n = self.slots.len;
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
            if (next == cur) self.drop_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ReplicationSlots, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.slots.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const blt_st = self.bloat_warning_style.over(self.style);
        const ina_st = self.inactive_danger_style.over(self.style);
        const lsn_st = self.lsn_info_style.over(self.style);
        const inactive = self.inactiveCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}MB WAL · {d} down",
                .{ self.totalRetainedWalMb(), inactive },
                if (inactive > 0) ina_st else act_st,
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
            const sl = self.slots[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const bloated = sl.retained_wal_mb >= self.warn_retained_mb;
            const row_st = if (!sl.active) ina_st else if (bloated) blt_st else act_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}MB", .{sl.retained_wal_mb}, row_st, buf);
            if (self.show_lsn) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{sl.flush_lsn}, lsn_st, buf);
            }

            rem = rows.left(
                rem,
                if (sl.active) "[●LIVE] " else "[✕DOWN] ",
                row_st,
                buf,
            );
            if (self.show_kinds) {
                rem = rows.left(
                    rem,
                    switch (sl.kind) {
                        .physical => "PHYS ",
                        .logical => "LOGI ",
                    },
                    meta,
                    buf,
                );
            }
            rows.cut(
                rem,
                sl.slot_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "replication slots counts inactive slots and sums retained wal" {
    var rs: ReplicationSlots = .{
        .slots = &.{
            .{ .slot_name = "eu_read_standby", .kind = .physical, .active = true, .retained_wal_mb = 48 },
            .{ .slot_name = "cdc_debezium_old", .kind = .logical, .active = false, .retained_wal_mb = 4120 },
        },
    };
    try testing.expectEqual(@as(usize, 1), rs.inactiveCount());
    try testing.expectEqual(@as(u64, 4168), rs.totalRetainedWalMb());
    try testing.expect(rs.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rs.selected);
    try testing.expect(rs.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expectEqual(@as(?usize, 1), rs.takeDrop());
    try testing.expect(rs.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!rs.show_lsn);
    try testing.expect(rs.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!rs.show_kinds);
    try testing.expect(rs.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rs.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rs.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rs, "");
    try expectRender(testing.allocator, 1, 1, ReplicationSlots{}, "N");
}
