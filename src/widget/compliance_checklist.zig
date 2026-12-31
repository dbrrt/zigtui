//! `ComplianceChecklist`: benchmark controls table (`SOC2`, `CIS`, `ISO-27001`)
//! rolling up passing, failing, and waived evidence checks.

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

pub const ControlComplianceState = enum {
    passing,
    failing,
    waived,
};

pub const ComplianceControlRow = struct {
    control_id: []const u8,
    title: []const u8,
    passing_checks: u16 = 12,
    total_checks: u16 = 12,
    state: ControlComplianceState = .passing,
};

pub const ComplianceChecklist = struct {
    framework_title: []const u8 = "Compliance: SOC2 Type II",
    controls: []const ComplianceControlRow = &.{},
    selected: usize = 0,
    evidence_requested: ?usize = null,
    show_check_counts: bool = true,
    show_control_ids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No compliance controls loaded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green),
    waived_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    id_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failingControlCount(self: ComplianceChecklist) usize {
        var count: usize = 0;
        for (self.controls) |ct| {
            if (ct.state == .failing) count += 1;
        }
        return count;
    }

    pub fn takeEvidence(self: *ComplianceChecklist) ?usize {
        const e = self.evidence_requested;
        self.evidence_requested = null;
        return e;
    }

    pub fn handleKey(self: *ComplianceChecklist, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_check_counts = !self.show_check_counts;
            return true;
        }
        if (key.matches('i', .{})) {
            self.show_control_ids = !self.show_control_ids;
            return true;
        }
        const n = self.controls.len;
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
            self.evidence_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ComplianceChecklist, event: MouseEvent, area: Rect) bool {
        const n = self.controls.len;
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
            if (next == cur) self.evidence_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ComplianceChecklist, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.controls.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pas_st = self.pass_success_style.over(self.style);
        const wav_st = self.waived_warning_style.over(self.style);
        const fl_st = self.fail_danger_style.over(self.style);
        const id_st = self.id_info_style.over(self.style);
        const failing = self.failingControlCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} ctrl · {d} fail",
                .{ n, failing },
                if (failing > 0) fl_st else pas_st,
                buf,
            );
            rows.cut(hdr, self.framework_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ct = self.controls[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (ct.state) {
                .passing => pas_st,
                .waived => wav_st,
                .failing => fl_st,
            };
            const s_tag = switch (ct.state) {
                .passing => "[✓PASS] ",
                .waived => "[~WAIV] ",
                .failing => "[✕FAIL] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_check_counts) {
                rem = rows.rightFmt(rem, 6, " {d}/{d}chk", .{ ct.passing_checks, ct.total_checks }, s_st, buf);
            }

            rem = rows.left(rem, s_tag, s_st, buf);
            if (self.show_control_ids) {
                rem = rows.left(rem, ct.control_id, id_st, buf);
                rem = rows.left(rem, " ", self.style, buf);
            }
            rows.cut(
                rem,
                ct.title,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "compliance checklist counts failing controls and opens evidence details" {
    var cc: ComplianceChecklist = .{
        .controls = &.{
            .{ .control_id = "CC6.1", .title = "MFA on bastion access", .passing_checks = 18, .total_checks = 18, .state = .passing },
            .{ .control_id = "CIS-2.4", .title = "S3 public block enabled", .passing_checks = 11, .total_checks = 12, .state = .failing },
        },
    };
    try testing.expectEqual(@as(usize, 1), cc.failingControlCount());
    try testing.expect(cc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cc.selected);
    try testing.expect(cc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cc.takeEvidence());
    try testing.expect(cc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!cc.show_check_counts);
    try testing.expect(cc.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!cc.show_control_ids);
    try testing.expect(cc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cc, "");
    try expectRender(testing.allocator, 1, 1, ComplianceChecklist{}, "N");
}
