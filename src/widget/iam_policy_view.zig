//! `IamPolicyView`: IAM policy statement inspector highlighting `Allow`/`Deny`,
//! wildcard `*` over-privilege warnings, principals, and condition keys.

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

pub const IamEffect = enum {
    allow,
    deny,
};

pub const IamStatementRow = struct {
    sid: []const u8,
    effect: IamEffect = .allow,
    action_pattern: []const u8,
    resource_pattern: []const u8 = "*",
    condition_key: []const u8 = "",
};

pub const IamPolicyView = struct {
    policy_name: []const u8 = "IAM: role/bistro-order-api",
    statements: []const IamStatementRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_conditions: bool = true,
    show_wildcard_alerts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No IAM policy statements",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    allow_success_style: Style = Style.default.withFg(.green).withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    wildcard_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    action_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isWildcardRisk(st: IamStatementRow) bool {
        if (st.effect != .allow) return false;
        return std.mem.indexOfScalar(u8, st.action_pattern, '*') != null and
            std.mem.eql(u8, st.resource_pattern, "*");
    }

    pub fn wildcardRiskCount(self: IamPolicyView) usize {
        var count: usize = 0;
        for (self.statements) |st| {
            if (isWildcardRisk(st)) count += 1;
        }
        return count;
    }

    pub fn takeOpen(self: *IamPolicyView) ?usize {
        const o = self.open_requested;
        self.open_requested = null;
        return o;
    }

    pub fn handleKey(self: *IamPolicyView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_conditions = !self.show_conditions;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_wildcard_alerts = !self.show_wildcard_alerts;
            return true;
        }
        const n = self.statements.len;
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
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IamPolicyView, event: MouseEvent, area: Rect) bool {
        const n = self.statements.len;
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
            if (next == cur) self.open_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IamPolicyView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.statements.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const alw_st = self.allow_success_style.over(self.style);
        const dny_st = self.deny_danger_style.over(self.style);
        const wld_st = self.wildcard_warning_style.over(self.style);
        const act_st = self.action_info_style.over(self.style);
        const risks = self.wildcardRiskCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} stmt · {d} *risk",
                .{ n, risks },
                if (risks > 0) wld_st else alw_st,
                buf,
            );
            rows.cut(hdr, self.policy_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const st = self.statements[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const risky = isWildcardRisk(st);
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_wildcard_alerts and risky) {
                rem = rows.right(rem, " [!WILDCARD]", 6, wld_st, buf);
            }
            if (self.show_conditions and st.condition_key.len > 0) {
                rem = rows.rightFmt(rem, 6, " if:{s}", .{st.condition_key}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " on:{s}", .{st.resource_pattern}, meta, buf);

            rem = rows.left(
                rem,
                switch (st.effect) {
                    .allow => "[ALLOW] ",
                    .deny => "[DENY]  ",
                },
                switch (st.effect) {
                    .allow => if (risky) wld_st else alw_st,
                    .deny => dny_st,
                },
                buf,
            );
            var sbuf: [56]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s}: {s}", .{ st.sid, st.action_pattern }) catch st.sid;
            rows.cut(
                rem,
                stxt,
                if (is_sel) self.selected_style.over(self.style) else act_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "iam policy view flags wildcard allow statements and toggles conditions" {
    var ip: IamPolicyView = .{
        .statements = &.{
            .{ .sid = "S3MenuRead", .effect = .allow, .action_pattern = "s3:GetObject", .resource_pattern = "arn:menu/*", .condition_key = "aws:Vpc" },
            .{ .sid = "LegacyKmsAll", .effect = .allow, .action_pattern = "kms:*", .resource_pattern = "*" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ip.wildcardRiskCount());
    try testing.expect(ip.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ip.selected);
    try testing.expect(ip.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ip.takeOpen());
    try testing.expect(ip.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!ip.show_conditions);
    try testing.expect(ip.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!ip.show_wildcard_alerts);
    try testing.expect(ip.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ip.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ip.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ip, "");
    try expectRender(testing.allocator, 1, 1, IamPolicyView{}, "N");
}
