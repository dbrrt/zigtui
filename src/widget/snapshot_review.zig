//! `SnapshotReview`: golden/snapshot test diff reviewer with side-by-side
//! expected vs actual output and `a` (accept) / `x` (reject) review keys.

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

pub const SnapshotVerdict = enum {
    pending,
    accepted,
    rejected,
};

pub const SnapshotLinePair = struct {
    expected: []const u8,
    actual: []const u8,
    changed: bool = false,
};

pub const SnapshotReview = struct {
    snapshot_name: []const u8 = "golden/output.snap",
    verdict: SnapshotVerdict = .pending,
    lines: []const SnapshotLinePair = &.{},
    selected: usize = 0,
    show_line_numbers: bool = true,
    show_key_hints: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No snapshot lines",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    expected_danger_style: Style = Style.default.withFg(.red),
    actual_success_style: Style = Style.default.withFg(.green).withBold(),
    verdict_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    gutter_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: SnapshotVerdict) []const u8 {
        return switch (v) {
            .pending => "[? PEND]",
            .accepted => "[✓ ACC]",
            .rejected => "[✕ REJ]",
        };
    }

    pub fn changedCount(self: SnapshotReview) usize {
        var count: usize = 0;
        for (self.lines) |ln| {
            if (ln.changed) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *SnapshotReview, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.verdict = .accepted;
            return true;
        }
        if (key.matches('x', .{})) {
            self.verdict = .rejected;
            return true;
        }
        if (key.matches('u', .{})) {
            self.verdict = .pending;
            return true;
        }
        if (key.matches('n', .{})) {
            self.show_line_numbers = !self.show_line_numbers;
            return true;
        }
        if (key.matches('h', .{})) {
            self.show_key_hints = !self.show_key_hints;
            return true;
        }
        const n = self.lines.len;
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
        return false;
    }

    pub fn handleMouse(self: *SnapshotReview, event: MouseEvent, area: Rect) bool {
        const n = self.lines.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: SnapshotReview, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const exp_st = self.expected_danger_style.over(self.style);
        const act_st = self.actual_success_style.over(self.style);
        const vrd_st = switch (self.verdict) {
            .pending => self.verdict_warning_style.over(self.style),
            .accepted => act_st,
            .rejected => exp_st,
        };
        const gut_st = self.gutter_style.over(self.style);
        const brd_st = self.border_style.over(self.style);
        const lbl_st = self.label_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_key_hints) {
                hdr = rows.right(hdr, " [a:ok x:no]", 6, meta, buf);
            }
            hdr = rows.rightFmt(hdr, 6, " {s} {d}Δ", .{ verdictBadge(self.verdict), self.changedCount() }, vrd_st, buf);
            rows.cut(hdr, self.snapshot_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ln = self.lines[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 3) continue;

            var rem: Rect = .init(body.x + 1, y, body.width - 1, 1);
            if (self.show_line_numbers and rem.width > 8) {
                var nbuf: [10]u8 = undefined;
                const ntxt = std.fmt.bufPrint(&nbuf, "{d:>2} ", .{(idx + 1) % 100}) catch "";
                rem = rows.left(rem, ntxt, gut_st, buf);
            }
            if (rem.width < 5) continue;

            const left_w: u16 = (rem.width - 1) / 2;
            const right_w: u16 = rem.width - 1 - left_w;

            var left_r: Rect = .init(rem.x, y, left_w, 1);
            left_r = rows.left(left_r, if (ln.changed) "- " else "  ", if (ln.changed) exp_st else gut_st, buf);
            rows.cut(
                left_r,
                ln.expected,
                if (is_sel) self.selected_style.over(self.style) else if (ln.changed) exp_st else lbl_st,
                buf,
            );

            _ = buf.setCell(rem.x + left_w, y, "│", brd_st);

            var right_r: Rect = .init(rem.x + left_w + 1, y, right_w, 1);
            right_r = rows.left(right_r, if (ln.changed) "+ " else "  ", if (ln.changed) act_st else gut_st, buf);
            rows.cut(
                right_r,
                ln.actual,
                if (is_sel) self.selected_style.over(self.style) else if (ln.changed) act_st else lbl_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "snapshot review counts changed lines and handles accept and reject keys" {
    var sr: SnapshotReview = .{
        .snapshot_name = "golden/menu_receipt.snap",
        .lines = &.{
            .{ .expected = "Dish: Ramen", .actual = "Dish: Ramen", .changed = false },
            .{ .expected = "Total: $14.00", .actual = "Total: $15.50", .changed = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), sr.changedCount());
    try testing.expect(sr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sr.selected);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expectEqual(SnapshotVerdict.accepted, sr.verdict);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(SnapshotVerdict.rejected, sr.verdict);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(!sr.show_line_numbers);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!sr.show_key_hints);
    try testing.expect(sr.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sr, "");
    try expectRender(testing.allocator, 1, 1, SnapshotReview{}, "N");
}
