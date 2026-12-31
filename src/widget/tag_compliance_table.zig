//! `TagComplianceTable`: cloud resource tagging audit (`owner`, `cost-center`,
//! `env`) scoring coverage `%` and untagged count by account and service.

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

pub const TagAuditRow = struct {
    scope_name: []const u8,
    missing_tag_hint: []const u8 = "cost-center",
    coverage_pct: u8 = 94,
    untagged_count: u16 = 3,
};

pub const TagComplianceTable = struct {
    title: []const u8 = "Tag Compliance (owner/cc/env)",
    min_coverage_pct: u8 = 90,
    scopes: []const TagAuditRow = &.{},
    selected: usize = 0,
    remediate_requested: ?usize = null,
    show_missing_tags: bool = true,
    show_untagged_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No accounts in tag audit",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    compliant_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    breach_danger_style: Style = Style.default.withFg(.red).withBold(),
    tag_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn nonCompliantCount(self: TagComplianceTable) usize {
        var count: usize = 0;
        for (self.scopes) |sc| {
            if (sc.coverage_pct < self.min_coverage_pct) count += 1;
        }
        return count;
    }

    pub fn takeRemediate(self: *TagComplianceTable) ?usize {
        const r = self.remediate_requested;
        self.remediate_requested = null;
        return r;
    }

    pub fn handleKey(self: *TagComplianceTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_missing_tags = !self.show_missing_tags;
            return true;
        }
        if (key.matches('u', .{})) {
            self.show_untagged_counts = !self.show_untagged_counts;
            return true;
        }
        const n = self.scopes.len;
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
            self.remediate_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TagComplianceTable, event: MouseEvent, area: Rect) bool {
        const n = self.scopes.len;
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
            if (next == cur) self.remediate_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TagComplianceTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.scopes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.compliant_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const bad_st = self.breach_danger_style.over(self.style);
        const tag_st = self.tag_info_style.over(self.style);
        const bad = self.nonCompliantCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "min {d}% · {d} breach",
                .{ @min(self.min_coverage_pct, 100), bad },
                if (bad > 0) bad_st else ok_st,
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
            const sc = self.scopes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = @min(sc.coverage_pct, 100);
            const row_st = if (pct < 75) bad_st else if (pct < self.min_coverage_pct) wrn_st else ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_untagged_counts) {
                rem = rows.rightFmt(rem, 6, " -{d}res", .{sc.untagged_count}, meta, buf);
            }
            if (self.show_missing_tags and sc.untagged_count > 0) {
                rem = rows.rightFmt(rem, 6, " !{s}", .{sc.missing_tag_hint}, tag_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, row_st, buf);

            rem = rows.left(
                rem,
                if (pct >= self.min_coverage_pct) "[✓TAG] " else "[!GAP] ",
                row_st,
                buf,
            );
            rows.cut(
                rem,
                sc.scope_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "tag compliance table flags accounts below minimum tag coverage" {
    var tc: TagComplianceTable = .{
        .min_coverage_pct = 90,
        .scopes = &.{
            .{ .scope_name = "prod-eu / eks", .missing_tag_hint = "owner", .coverage_pct = 97, .untagged_count = 2 },
            .{ .scope_name = "sandbox / ec2", .missing_tag_hint = "cost-center", .coverage_pct = 68, .untagged_count = 24 },
        },
    };
    try testing.expectEqual(@as(usize, 1), tc.nonCompliantCount());
    try testing.expect(tc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tc.selected);
    try testing.expect(tc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), tc.takeRemediate());
    try testing.expect(tc.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!tc.show_missing_tags);
    try testing.expect(tc.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!tc.show_untagged_counts);
    try testing.expect(tc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), tc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    tc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, tc, "");
    try expectRender(testing.allocator, 1, 1, TagComplianceTable{}, "N");
}
