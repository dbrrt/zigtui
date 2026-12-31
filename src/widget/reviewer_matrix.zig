//! `ReviewerMatrix`: reviewers-by-team approval grid tracking requested,
//! commented, changes-requested, and approved review states.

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

pub const ReviewVerdictState = enum {
    requested,
    commented,
    changes_requested,
    approved,
};

pub const ReviewerRow = struct {
    handle: []const u8,
    team: []const u8 = "",
    verdict: ReviewVerdictState = .requested,
    codeowner: bool = false,
    comments: u16 = 0,
};

pub const ReviewerMatrix = struct {
    title: []const u8 = "Reviewers",
    required_approvals: u8 = 2,
    reviewers: []const ReviewerRow = &.{},
    selected: usize = 0,
    ping_requested: ?usize = null,
    show_teams: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No reviewers assigned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    approve_success_style: Style = Style.default.withFg(.green).withBold(),
    changes_danger_style: Style = Style.default.withFg(.red).withBold(),
    comment_info_style: Style = Style.default.withFg(.cyan),
    wait_warning_style: Style = Style.default.withFg(.yellow),
    owner_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn approvedCount(self: ReviewerMatrix) usize {
        var count: usize = 0;
        for (self.reviewers) |rv| {
            if (rv.verdict == .approved) count += 1;
        }
        return count;
    }

    pub fn changesRequestedCount(self: ReviewerMatrix) usize {
        var count: usize = 0;
        for (self.reviewers) |rv| {
            if (rv.verdict == .changes_requested) count += 1;
        }
        return count;
    }

    pub fn isQuorumMet(self: ReviewerMatrix) bool {
        return self.changesRequestedCount() == 0 and self.approvedCount() >= self.required_approvals;
    }

    pub fn takePing(self: *ReviewerMatrix) ?usize {
        const p = self.ping_requested;
        self.ping_requested = null;
        return p;
    }

    pub fn verdictTag(v: ReviewVerdictState) []const u8 {
        return switch (v) {
            .approved => "✓ APPRV",
            .changes_requested => "✕ CHG  ",
            .commented => "• CMNT ",
            .requested => "~ WAIT ",
        };
    }

    pub fn handleKey(self: *ReviewerMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_teams = !self.show_teams;
            return true;
        }
        const n = self.reviewers.len;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.ping_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ReviewerMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.reviewers.len;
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
            if (next == cur) self.ping_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ReviewerMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.reviewers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const app_st = self.approve_success_style.over(self.style);
        const chg_st = self.changes_danger_style.over(self.style);
        const cmn_st = self.comment_info_style.over(self.style);
        const wai_st = self.wait_warning_style.over(self.style);
        const own_st = self.owner_accent_style.over(self.style);

        const quorum = self.isQuorumMet();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} approved {s}",
                .{ self.approvedCount(), self.required_approvals, if (quorum) "[READY]" else "[BLOCK]" },
                if (quorum) app_st else if (self.changesRequestedCount() > 0) chg_st else wai_st,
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
            const rv = self.reviewers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const v_st = switch (rv.verdict) {
                .approved => app_st,
                .changes_requested => chg_st,
                .commented => cmn_st,
                .requested => wai_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 4, " {d}c", .{rv.comments}, meta, buf);
            if (rv.codeowner) {
                rem = rows.right(rem, " [OWN]", 4, own_st, buf);
            }

            var vbuf: [16]u8 = undefined;
            const vtxt = std.fmt.bufPrint(&vbuf, "[{s}] ", .{verdictTag(rv.verdict)}) catch "";
            rem = rows.left(rem, vtxt, v_st, buf);

            var hbuf: [24]u8 = undefined;
            const htxt = std.fmt.bufPrint(&hbuf, "@{s:<11} ", .{rv.handle}) catch rv.handle;
            rem = rows.left(
                rem,
                htxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_teams and rv.team.len > 0) {
                rows.cut(rem, rv.team, cmn_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "reviewer matrix checks approval quorum and pings pending reviewer" {
    var rm: ReviewerMatrix = .{
        .required_approvals = 2,
        .reviewers = &.{
            .{ .handle = "auguste", .team = "sauces", .verdict = .approved, .codeowner = true, .comments = 2 },
            .{ .handle = "marie", .team = "pastry", .verdict = .requested, .comments = 0 },
        },
    };
    try testing.expect(!rm.isQuorumMet());
    try testing.expect(rm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rm.selected);
    try testing.expect(rm.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), rm.takePing());
    try testing.expect(rm.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!rm.show_teams);
    try testing.expect(rm.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rm, "");
    try expectRender(testing.allocator, 1, 1, ReviewerMatrix{}, "N");
}
