//! `BranchProtectionCard`: target-branch policy checklist (`2 approvals`,
//! `signed commits`, `linear history`, `passing checks`).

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

pub const ProtectionRule = struct {
    label: []const u8,
    satisfied: bool = true,
    required: bool = true,
    detail: []const u8 = "",
};

pub const BranchProtectionCard = struct {
    branch_name: []const u8 = "main",
    rules: []const ProtectionRule = &.{},
    selected: usize = 0,
    bypass_requested: ?usize = null,
    show_details: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No branch protection rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    block_danger_style: Style = Style.default.withFg(.red).withBold(),
    opt_warning_style: Style = Style.default.withFg(.yellow),
    detail_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn blockingCount(self: BranchProtectionCard) usize {
        var count: usize = 0;
        for (self.rules) |rl| {
            if (rl.required and !rl.satisfied) count += 1;
        }
        return count;
    }

    pub fn canMerge(self: BranchProtectionCard) bool {
        return self.blockingCount() == 0;
    }

    pub fn takeBypass(self: *BranchProtectionCard) ?usize {
        const b = self.bypass_requested;
        self.bypass_requested = null;
        return b;
    }

    pub fn handleKey(self: *BranchProtectionCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_details = !self.show_details;
            return true;
        }
        const n = self.rules.len;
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
        if (key.is(.enter) or key.matches('b', .{})) {
            self.bypass_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BranchProtectionCard, event: MouseEvent, area: Rect) bool {
        const n = self.rules.len;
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
            if (next == cur) self.bypass_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BranchProtectionCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.rules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.pass_success_style.over(self.style);
        const blk_st = self.block_danger_style.over(self.style);
        const opt_st = self.opt_warning_style.over(self.style);
        const det_st = self.detail_info_style.over(self.style);

        const blk = self.blockingCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}",
                .{if (blk == 0) "[MERGE ALLOWED]" else "[MERGE BLOCKED]"},
                if (blk == 0) ok_st else blk_st,
                buf,
            );
            var tbuf: [48]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "Protection: {s}", .{self.branch_name}) catch self.branch_name;
            rows.cut(hdr, ttxt, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rl = self.rules[idx];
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
            if (self.show_details and rl.detail.len > 0) {
                rem = rows.rightFmt(rem, 4, " {s}", .{rl.detail}, det_st, buf);
            }

            const tag = if (rl.satisfied) "[✓] " else if (rl.required) "[✕] " else "[!] ";
            const t_st = if (rl.satisfied) ok_st else if (rl.required) blk_st else opt_st;
            rem = rows.left(rem, tag, t_st, buf);

            rows.cut(
                rem,
                rl.label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "branch protection card evaluates blocking rules and requests admin bypass" {
    var bp: BranchProtectionCard = .{
        .branch_name = "main",
        .rules = &.{
            .{ .label = "Require 2 review approvals", .satisfied = true, .detail = "2/2" },
            .{ .label = "Require signed commits", .satisfied = false, .required = true, .detail = "1 unsigned" },
            .{ .label = "Linear commit history", .satisfied = true, .detail = "rebase" },
        },
    };
    try testing.expect(!bp.canMerge());
    try testing.expectEqual(@as(usize, 1), bp.blockingCount());
    try testing.expect(bp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bp.selected);
    try testing.expect(bp.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expectEqual(@as(?usize, 1), bp.takeBypass());
    try testing.expect(bp.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!bp.show_details);
    try testing.expect(bp.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), bp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bp, "");
    try expectRender(testing.allocator, 1, 1, BranchProtectionCard{}, "N");
}
