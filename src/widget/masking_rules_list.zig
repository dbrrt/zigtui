//! `MaskingRulesList`: dynamic data-masking and row-level-security (RLS)
//! policies table showing masking strategy, exempt role, and masked sample output.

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

pub const MaskingStrategyKind = enum {
    redact_full,
    partial_mask,
    salted_hash,
    rls_predicate,
};

pub const MaskingPolicyRow = struct {
    target_column: []const u8,
    strategy: MaskingStrategyKind = .partial_mask,
    exempt_role: []const u8 = "sec_auditor",
    masked_preview: []const u8 = "***",
    enforced: bool = true,
};

pub const MaskingRulesList = struct {
    title: []const u8 = "Masking & RLS Policies",
    policies: []const MaskingPolicyRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_previews: bool = true,
    show_exempt_roles: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No masking or RLS policies",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    enforced_success_style: Style = Style.default.withFg(.green).withBold(),
    bypassed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    preview_accent_style: Style = Style.default.withFg(.magenta),
    role_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn strategyTag(s: MaskingStrategyKind) []const u8 {
        return switch (s) {
            .redact_full => "REDACT",
            .partial_mask => "PART  ",
            .salted_hash => "SHA256",
            .rls_predicate => "RLS   ",
        };
    }

    pub fn bypassedCount(self: MaskingRulesList) usize {
        var count: usize = 0;
        for (self.policies) |pl| {
            if (!pl.enforced) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *MaskingRulesList) ?usize {
        const req = self.toggle_requested;
        self.toggle_requested = null;
        return req;
    }

    pub fn handleKey(self: *MaskingRulesList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_previews = !self.show_previews;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_exempt_roles = !self.show_exempt_roles;
            return true;
        }
        const n = self.policies.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MaskingRulesList, event: MouseEvent, area: Rect) bool {
        const n = self.policies.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MaskingRulesList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.policies.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const enf_st = self.enforced_success_style.over(self.style);
        const byp_st = self.bypassed_warning_style.over(self.style);
        const prv_st = self.preview_accent_style.over(self.style);
        const rol_st = self.role_info_style.over(self.style);
        const bypassed = self.bypassedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} active",
                .{ n -| bypassed, n },
                if (bypassed > 0) byp_st else enf_st,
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
            const pl = self.policies[idx];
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
            if (self.show_previews and pl.masked_preview.len > 0) {
                rem = rows.rightFmt(rem, 6, " ->{s}", .{pl.masked_preview}, prv_st, buf);
            }
            if (self.show_exempt_roles and pl.exempt_role.len > 0) {
                rem = rows.rightFmt(rem, 6, " !{s}", .{pl.exempt_role}, rol_st, buf);
            }

            rem = rows.left(
                rem,
                if (pl.enforced) "✓ " else "~ ",
                if (pl.enforced) enf_st else byp_st,
                buf,
            );
            rem = rows.left(rem, strategyTag(pl.strategy), meta, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                pl.target_column,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "masking rules list counts bypassed policies and toggles previews and roles" {
    var mr: MaskingRulesList = .{
        .policies = &.{
            .{ .target_column = "guests.card_last4", .strategy = .partial_mask, .exempt_role = "billing_bot", .masked_preview = "****-4821", .enforced = true },
            .{ .target_column = "orders.bistro_id", .strategy = .rls_predicate, .exempt_role = "hq_analyst", .masked_preview = "tenant=cur", .enforced = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), mr.bypassedCount());
    try testing.expect(mr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mr.selected);
    try testing.expect(mr.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mr.takeToggle());
    try testing.expect(mr.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!mr.show_previews);
    try testing.expect(mr.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!mr.show_exempt_roles);
    try testing.expect(mr.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), mr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mr, "");
    try expectRender(testing.allocator, 1, 1, MaskingRulesList{}, "N");
}
