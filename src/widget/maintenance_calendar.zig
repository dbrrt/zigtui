//! `MaintenanceCalendar`: planned change-freeze and maintenance-window schedule
//! flagging overlapping risky deployments.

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

pub const WindowKind = enum {
    maintenance,
    change_freeze,
    risky_deploy,
};

pub const MaintenanceWindowRow = struct {
    window_name: []const u8,
    schedule_slot: []const u8,
    owner_team: []const u8 = "sre",
    kind: WindowKind = .maintenance,
    overlap_conflict: bool = false,
};

pub const MaintenanceCalendar = struct {
    calendar_title: []const u8 = "Maintenance & Freeze Schedule",
    windows: []const MaintenanceWindowRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_owners: bool = true,
    show_conflict_flags: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No maintenance windows scheduled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clear_success_style: Style = Style.default.withFg(.green),
    freeze_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    conflict_danger_style: Style = Style.default.withFg(.red).withBold(),
    slot_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: WindowKind) []const u8 {
        return switch (k) {
            .maintenance => "[MAINT] ",
            .change_freeze => "[FREEZ] ",
            .risky_deploy => "[DEPLY] ",
        };
    }

    pub fn conflictCount(self: MaintenanceCalendar) usize {
        var count: usize = 0;
        for (self.windows) |w| {
            if (w.overlap_conflict) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *MaintenanceCalendar) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *MaintenanceCalendar, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_owners = !self.show_owners;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_conflict_flags = !self.show_conflict_flags;
            return true;
        }
        const n = self.windows.len;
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

    pub fn handleMouse(self: *MaintenanceCalendar, event: MouseEvent, area: Rect) bool {
        const n = self.windows.len;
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

    pub fn render(self: MaintenanceCalendar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.windows.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const clr_st = self.clear_success_style.over(self.style);
        const frz_st = self.freeze_warning_style.over(self.style);
        const cnf_st = self.conflict_danger_style.over(self.style);
        const slt_st = self.slot_info_style.over(self.style);
        const conflicts = self.conflictCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} win · {d} clash",
                .{ n, conflicts },
                if (conflicts > 0) cnf_st else clr_st,
                buf,
            );
            rows.cut(hdr, self.calendar_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const w = self.windows[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = if (w.overlap_conflict)
                cnf_st
            else switch (w.kind) {
                .maintenance => slt_st,
                .change_freeze => frz_st,
                .risky_deploy => clr_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_conflict_flags) {
                rem = rows.right(
                    rem,
                    if (w.overlap_conflict) " [!CLASH]" else " [✓OK]   ",
                    6,
                    if (w.overlap_conflict) cnf_st else clr_st,
                    buf,
                );
            }
            if (self.show_owners) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{w.owner_team}, meta, buf);
            }

            rem = rows.left(rem, kindTag(w.kind), k_st, buf);
            rem = rows.left(rem, w.schedule_slot, slt_st, buf);
            rem = rows.left(rem, " ", self.style, buf);
            rows.cut(
                rem,
                w.window_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "maintenance calendar flags overlapping freeze clashes and toggles owners" {
    var mc: MaintenanceCalendar = .{
        .calendar_title = "Windows: bistro-ops",
        .windows = &.{
            .{ .window_name = "Fri Dinner Freeze", .schedule_slot = "Fri 18-23", .owner_team = "ops", .kind = .change_freeze },
            .{ .window_name = "PG Minor Upgrade", .schedule_slot = "Fri 21-22", .owner_team = "dba", .kind = .risky_deploy, .overlap_conflict = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), mc.conflictCount());
    try testing.expect(mc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mc.selected);
    try testing.expect(mc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mc.takeInspect());
    try testing.expect(mc.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!mc.show_owners);
    try testing.expect(mc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!mc.show_conflict_flags);
    try testing.expect(mc.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), mc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mc, "");
    try expectRender(testing.allocator, 1, 1, MaintenanceCalendar{}, "N");
}
