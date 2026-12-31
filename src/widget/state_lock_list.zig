//! `StateLockList`: infrastructure state locks table (`Terraform`/`Pulumi`)
//! showing workspace, holder, operation, acquired age, and force-unlock key.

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

pub const StateLockRow = struct {
    workspace: []const u8,
    holder: []const u8 = "ci-runner",
    operation: []const u8 = "apply",
    age_label: []const u8 = "3m",
    stale: bool = false,
};

pub const StateLockList = struct {
    title: []const u8 = "IaC State Locks",
    locks: []const StateLockRow = &.{},
    selected: usize = 0,
    unlock_requested: ?usize = null,
    show_operations: bool = true,
    show_ages: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active infrastructure state locks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    op_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    workspace_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn staleLockCount(self: StateLockList) usize {
        var count: usize = 0;
        for (self.locks) |lk| {
            if (lk.stale) count += 1;
        }
        return count;
    }

    pub fn takeForceUnlock(self: *StateLockList) ?usize {
        const u = self.unlock_requested;
        self.unlock_requested = null;
        return u;
    }

    pub fn handleKey(self: *StateLockList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_operations = !self.show_operations;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_ages = !self.show_ages;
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
        if (key.is(.enter) or key.matches('u', .{})) {
            self.unlock_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StateLockList, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.unlock_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: StateLockList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.locks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const stl_st = self.stale_danger_style.over(self.style);
        const op_st = self.op_warning_style.over(self.style);
        const ws_st = self.workspace_info_style.over(self.style);
        const stale = self.staleLockCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} locks · {d} stale",
                .{ n, stale },
                if (stale > 0) stl_st else act_st,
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

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_ages) {
                rem = rows.rightFmt(rem, 6, " {s}", .{lk.age_label}, if (lk.stale) stl_st else meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " @{s}", .{lk.holder}, meta, buf);
            if (self.show_operations) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{lk.operation}, op_st, buf);
            }

            rem = rows.left(
                rem,
                if (lk.stale) "[!STALE] " else "[■LOCK]  ",
                if (lk.stale) stl_st else act_st,
                buf,
            );
            rows.cut(
                rem,
                lk.workspace,
                if (is_sel) self.selected_style.over(self.style) else ws_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "state lock list counts stale locks and requests force unlock" {
    var sl: StateLockList = .{
        .locks = &.{
            .{ .workspace = "tf/prod-rds-recipes", .holder = "ci-481", .operation = "apply", .age_label = "42m", .stale = true },
            .{ .workspace = "tf/eu-eks-bistro", .holder = "mateo", .operation = "plan", .age_label = "2m", .stale = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), sl.staleLockCount());
    try testing.expect(sl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sl.selected);
    try testing.expect(sl.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expectEqual(@as(?usize, 1), sl.takeForceUnlock());
    try testing.expect(sl.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!sl.show_operations);
    try testing.expect(sl.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!sl.show_ages);
    try testing.expect(sl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sl, "");
    try expectRender(testing.allocator, 1, 1, StateLockList{}, "N");
}
