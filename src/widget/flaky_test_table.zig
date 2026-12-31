//! `FlakyTestTable`: intermittent test tracker displaying pass/fail history
//! squares, flake rate `%`, quarantine flag, and last failure reason.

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

pub const FlakyTestRow = struct {
    test_name: []const u8,
    history_mask: u8 = 0b11011011,
    flake_pct: u8 = 0,
    quarantined: bool = false,
    last_error: []const u8 = "",
};

pub const FlakyTestTable = struct {
    suite_name: []const u8 = "Flaky Test Tracker",
    tests: []const FlakyTestRow = &.{},
    selected: usize = 0,
    quarantine_toggled: ?usize = null,
    show_errors: bool = true,
    show_history: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No intermittent tests detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    quarantine_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rate_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn quarantinedCount(self: FlakyTestTable) usize {
        var count: usize = 0;
        for (self.tests) |t| {
            if (t.quarantined) count += 1;
        }
        return count;
    }

    pub fn takeQuarantineToggle(self: *FlakyTestTable) ?usize {
        const q = self.quarantine_toggled;
        self.quarantine_toggled = null;
        return q;
    }

    pub fn handleKey(self: *FlakyTestTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_errors = !self.show_errors;
            return true;
        }
        if (key.matches('h', .{})) {
            self.show_history = !self.show_history;
            return true;
        }
        const n = self.tests.len;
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
        if (key.is(.enter) or key.matches('q', .{})) {
            self.quarantine_toggled = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FlakyTestTable, event: MouseEvent, area: Rect) bool {
        const n = self.tests.len;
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
            if (next == cur) self.quarantine_toggled = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FlakyTestTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tests.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pas_st = self.pass_success_style.over(self.style);
        const fal_st = self.fail_danger_style.over(self.style);
        const qrn_st = self.quarantine_warning_style.over(self.style);
        const rat_st = self.rate_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} flaky · {d} qrn",
                .{ n, self.quarantinedCount() },
                qrn_st,
                buf,
            );
            rows.cut(hdr, self.suite_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tr = self.tests[idx];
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
            if (self.show_errors and tr.last_error.len > 0) {
                rem = rows.rightFmt(rem, 6, " !{s}", .{tr.last_error}, meta, buf);
            }
            const flk: u8 = @min(tr.flake_pct, 100);
            rem = rows.rightFmt(rem, 6, " {d:>2}%", .{flk}, if (flk >= 25) fal_st else rat_st, buf);

            if (self.show_history and rem.width > 14) {
                const slot_w: u16 = 11;
                const bx: u16 = rem.x + rem.width - slot_w;
                _ = buf.setCell(bx, y, " ", self.style);
                _ = buf.setCell(bx + 1, y, "[", trk_st);
                var bi: u3 = 0;
                while (true) : (bi += 1) {
                    const shift: u3 = 7 - bi;
                    const passed = ((tr.history_mask >> shift) & 1) == 1;
                    _ = buf.setCell(
                        bx + 2 + @as(u16, bi),
                        y,
                        if (passed) "■" else "✕",
                        if (passed) pas_st else fal_st,
                    );
                    if (bi == 7) break;
                }
                _ = buf.setCell(bx + 10, y, "]", trk_st);
                rem.width -= slot_w;
            }

            rem = rows.left(
                rem,
                if (tr.quarantined) "[QRN] " else "[ACT] ",
                if (tr.quarantined) qrn_st else rat_st,
                buf,
            );
            rows.cut(
                rem,
                tr.test_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "flaky test table counts quarantined tests and toggles history and errors" {
    var ft: FlakyTestTable = .{
        .suite_name = "Flaky Suite: bistro",
        .tests = &.{
            .{ .test_name = "oven_timer_race", .history_mask = 0b10110101, .flake_pct = 38, .quarantined = true, .last_error = "ETIMEDOUT" },
            .{ .test_name = "pos_sync_retry", .history_mask = 0b11101111, .flake_pct = 12, .quarantined = false, .last_error = "ECONNRESET" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ft.quarantinedCount());
    try testing.expect(ft.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ft.selected);
    try testing.expect(ft.handleKey(.{ .code = .{ .char = 'q' } }));
    try testing.expectEqual(@as(?usize, 1), ft.takeQuarantineToggle());
    try testing.expect(ft.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!ft.show_errors);
    try testing.expect(ft.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!ft.show_history);
    try testing.expect(ft.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ft.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ft.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ft, "");
    try expectRender(testing.allocator, 1, 1, FlakyTestTable{}, "N");
}
