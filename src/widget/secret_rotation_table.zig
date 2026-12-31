//! `SecretRotationTable`: managed credentials table tracking rotation cadence,
//! last rotated age, next window, and dual-key grace overlap.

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

pub const RotationHealth = enum {
    healthy,
    dual_key_overlap,
    due_soon,
    overdue,
};

pub const SecretRotationRow = struct {
    secret_path: []const u8,
    cadence_days: u16 = 30,
    age_days: u16 = 12,
    next_window: []const u8 = "18d",
    state: RotationHealth = .healthy,
};

pub const SecretRotationTable = struct {
    title: []const u8 = "Secret Rotation Schedule",
    secrets: []const SecretRotationRow = &.{},
    selected: usize = 0,
    rotate_requested: ?usize = null,
    show_cadence: bool = true,
    show_next_window: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No managed secrets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    overlap_info_style: Style = Style.default.withFg(.cyan).withBold(),
    due_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    overdue_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn overdueCount(self: SecretRotationTable) usize {
        var count: usize = 0;
        for (self.secrets) |sc| {
            if (sc.state == .overdue or sc.age_days > sc.cadence_days) count += 1;
        }
        return count;
    }

    pub fn takeRotate(self: *SecretRotationTable) ?usize {
        const r = self.rotate_requested;
        self.rotate_requested = null;
        return r;
    }

    pub fn handleKey(self: *SecretRotationTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_cadence = !self.show_cadence;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_next_window = !self.show_next_window;
            return true;
        }
        const n = self.secrets.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.rotate_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SecretRotationTable, event: MouseEvent, area: Rect) bool {
        const n = self.secrets.len;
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
            if (next == cur) self.rotate_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SecretRotationTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.secrets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const ovl_st = self.overlap_info_style.over(self.style);
        const due_st = self.due_warning_style.over(self.style);
        const ovd_st = self.overdue_danger_style.over(self.style);
        const overdue = self.overdueCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} keys · {d} overdue",
                .{ n, overdue },
                if (overdue > 0) ovd_st else ok_st,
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
            const sc = self.secrets[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (sc.state) {
                .healthy => ok_st,
                .dual_key_overlap => ovl_st,
                .due_soon => due_st,
                .overdue => ovd_st,
            };
            const s_tag = switch (sc.state) {
                .healthy => "[✓OK]   ",
                .dual_key_overlap => "[~2KEY] ",
                .due_soon => "[!SOON] ",
                .overdue => "[✕LATE] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_next_window) {
                rem = rows.rightFmt(rem, 6, " next:{s}", .{sc.next_window}, s_st, buf);
            }
            if (self.show_cadence) {
                rem = rows.rightFmt(rem, 6, " {d}d/{d}d", .{ sc.age_days, sc.cadence_days }, meta, buf);
            }

            rem = rows.left(rem, s_tag, s_st, buf);
            rows.cut(
                rem,
                sc.secret_path,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "secret rotation table flags overdue credentials and triggers rotate" {
    var sr: SecretRotationTable = .{
        .secrets = &.{
            .{ .secret_path = "vault/prod/pg-recipes", .cadence_days = 30, .age_days = 1, .next_window = "29d", .state = .dual_key_overlap },
            .{ .secret_path = "vault/prod/stripe-pos", .cadence_days = 90, .age_days = 96, .next_window = "-6d", .state = .overdue },
        },
    };
    try testing.expectEqual(@as(usize, 1), sr.overdueCount());
    try testing.expect(sr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sr.selected);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), sr.takeRotate());
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!sr.show_cadence);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!sr.show_next_window);
    try testing.expect(sr.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sr, "");
    try expectRender(testing.allocator, 1, 1, SecretRotationTable{}, "N");
}
