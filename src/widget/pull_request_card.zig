//! `PullRequestCard`: pull-request header card displaying state, branch target,
//! diff stats, CI check rollup, reviewer verdicts, and merge readiness.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PrCardState = enum { open, draft, merged, closed };

pub const ReviewerVerdict = enum { approved, changes_requested, commented, pending };

pub const PrReviewer = struct {
    handle: []const u8,
    verdict: ReviewerVerdict = .pending,
};

pub const PrCardAction = enum { merge, rerun_checks };

pub const PullRequestCard = struct {
    number: u32 = 0,
    title: []const u8 = "",
    author: []const u8 = "",
    source_branch: []const u8 = "HEAD",
    target_branch: []const u8 = "main",
    state: PrCardState = .open,
    additions: u32 = 0,
    deletions: u32 = 0,
    checks_passed: u16 = 0,
    checks_failed: u16 = 0,
    checks_pending: u16 = 0,
    conflicts: bool = false,
    reviewers: []const PrReviewer = &.{},
    action: ?PrCardAction = null,
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    branch_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Action triggered with `m`/Enter (merge) or `r` (rerun checks), once.
    pub fn takeAction(self: *PullRequestCard) ?PrCardAction {
        return rows.take(&self.action);
    }

    pub fn isMergeReady(self: PullRequestCard) bool {
        if (self.state != .open or self.conflicts or self.checks_failed > 0 or self.checks_pending > 0) return false;
        var approved = self.reviewers.len == 0;
        for (self.reviewers) |rv| {
            if (rv.verdict == .changes_requested) return false;
            if (rv.verdict == .approved) approved = true;
        }
        return approved;
    }

    pub fn handleKey(self: *PullRequestCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{}) or key.is(.enter)) {
            self.action = .merge;
            return true;
        }
        if (key.matches('r', .{})) {
            self.action = .rerun_checks;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PullRequestCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press) and area.height >= 2 and event.row == area.bottom() - 1) {
            self.action = .merge;
            return true;
        }
        return false;
    }

    pub fn render(self: PullRequestCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);

        // Row 0: state badge, #number, title, +add/-del.
        var r0 = rows.rowRect(area, 0);
        const badge_txt: []const u8 = switch (self.state) {
            .open => "[OPEN] ",
            .draft => "[DRAFT] ",
            .merged => "[MERGED] ",
            .closed => "[CLOSED] ",
        };
        const badge_st = switch (self.state) {
            .open => ok_st,
            .draft => meta,
            .merged => self.branch_accent_style.over(self.style),
            .closed => err_st,
        };
        r0 = rows.left(r0, badge_txt, badge_st, buf);
        if (self.number > 0) {
            r0 = rows.leftFmt(r0, "#{d} ", .{@min(self.number, 999_999)}, meta, buf);
        }
        var abuf: [32]u8 = undefined;
        var dbuf: [32]u8 = undefined;
        const add_s = format.compact(@floatFromInt(@min(self.additions, 10_000_000)), &abuf);
        const del_s = format.compact(@floatFromInt(@min(self.deletions, 10_000_000)), &dbuf);
        r0 = rows.rightFmt(r0, 6, "-{s}", .{del_s}, err_st, buf);
        r0 = rows.rightFmt(r0, 6, "+{s}", .{add_s}, ok_st, buf);
        rows.cut(r0, self.title, self.title_style.over(self.style), buf);
        if (area.height == 1) return;

        // Row 1: target <- source + author.
        var r1 = rows.rowRect(area, 1);
        if (self.author.len > 0) {
            r1 = rows.rightFmt(r1, 8, "by @{s}", .{self.author}, meta, buf);
        }
        _ = rows.leftFmt(
            r1,
            "{s} ← {s}",
            .{ self.target_branch, self.source_branch },
            self.branch_accent_style.over(self.style),
            buf,
        );
        if (area.height == 2) return;

        // Row 2: CI check rollup.
        var r2 = rows.rowRect(area, 2);
        r2 = rows.left(r2, "checks  ", meta, buf);
        r2 = rows.leftFmt(r2, "{d}✓ ", .{@min(self.checks_passed, 999)}, ok_st, buf);
        r2 = rows.leftFmt(r2, "{d}✗ ", .{@min(self.checks_failed, 999)}, if (self.checks_failed > 0) err_st else meta, buf);
        _ = rows.leftFmt(r2, "{d}◷", .{@min(self.checks_pending, 999)}, if (self.checks_pending > 0) warn_st else meta, buf);
        if (area.height == 3) return;

        // Row 3: reviewers.
        var r3 = rows.rowRect(area, 3);
        r3 = rows.left(r3, "reviews ", meta, buf);
        if (self.reviewers.len == 0) {
            rows.cut(r3, "none assigned", meta, buf);
        } else {
            for (self.reviewers) |rv| {
                if (r3.isEmpty()) break;
                const sym: []const u8 = switch (rv.verdict) {
                    .approved => "✓",
                    .changes_requested => "✗",
                    .commented => "•",
                    .pending => "○",
                };
                const vst = switch (rv.verdict) {
                    .approved => ok_st,
                    .changes_requested => err_st,
                    .commented => self.branch_accent_style.over(self.style),
                    .pending => warn_st,
                };
                r3 = rows.leftFmt(r3, "{s}@{s}  ", .{ sym, rv.handle }, vst, buf);
            }
        }
        if (area.height == 4) return;

        // Row 4: merge readiness verdict.
        var r4 = rows.rowRect(area, 4);
        if (self.state == .merged) {
            rows.cut(r4, "✓ Merged", self.branch_accent_style.over(self.style), buf);
        } else if (self.state == .closed) {
            rows.cut(r4, "✗ Closed", err_st, buf);
        } else if (self.state == .draft) {
            rows.cut(r4, "○ Draft — mark ready for review", meta, buf);
        } else if (self.conflicts) {
            rows.cut(r4, "✗ Blocked — merge conflicts", err_st, buf);
        } else if (self.checks_failed > 0) {
            rows.cut(r4, "✗ Blocked — failing checks", err_st, buf);
        } else if (self.isMergeReady()) {
            const btn_st = if (self.focused) self.selected_style.over(self.style) else ok_st;
            r4 = rows.right(r4, "[m merge]", 12, btn_st, buf);
            rows.cut(r4, "✓ Ready to merge", ok_st, buf);
        } else {
            rows.cut(r4, "◷ Awaiting required review or checks", warn_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pull request card renders status, branches, checks, reviewers and readiness" {
    var pr: PullRequestCard = .{
        .number = 214,
        .title = "split patio bill by seat",
        .author = "mio",
        .source_branch = "feat/seat-split",
        .target_branch = "main",
        .additions = 148,
        .deletions = 32,
        .checks_passed = 6,
        .checks_failed = 0,
        .checks_pending = 0,
        .reviewers = &.{
            .{ .handle = "ken", .verdict = .approved },
            .{ .handle = "ren", .verdict = .commented },
        },
    };
    try expectRender(
        testing.allocator,
        48,
        5,
        pr,
        \\[OPEN] #214 split patio bill by seat    +148 -32
        \\main ← feat/seat-split                   by @mio
        \\checks  6✓ 0✗ 0◷
        \\reviews ✓@ken  •@ren
        \\✓ Ready to merge                       [m merge]
        ,
    );
    try testing.expect(pr.isMergeReady());
    try testing.expect(pr.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expectEqual(PrCardAction.merge, pr.takeAction().?);
    try expectRender(testing.allocator, 0, 0, pr, "");
    try expectRender(testing.allocator, 1, 1, pr, "[");
}
