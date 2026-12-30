//! `PullRequestList`: filterable pull request inbox with review state, draft
//! indicator, diff stat, and age.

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

pub const PrReviewState = enum { approved, changes_requested, pending, draft };

pub const PrFilter = enum {
    all,
    ready,
    approved,
    draft,

    pub fn next(self: PrFilter) PrFilter {
        return switch (self) {
            .all => .ready,
            .ready => .approved,
            .approved => .draft,
            .draft => .all,
        };
    }

    pub fn matches(self: PrFilter, state: PrReviewState) bool {
        return switch (self) {
            .all => true,
            .ready => state != .draft,
            .approved => state == .approved,
            .draft => state == .draft,
        };
    }
};

pub const PullRequest = struct {
    number: u32,
    title: []const u8,
    author: []const u8 = "",
    review: PrReviewState = .pending,
    added: u32 = 0,
    removed: u32 = 0,
    age_ms: u64 = 0,
};

pub const PullRequestList = struct {
    items: []const PullRequest = &.{},
    filter: PrFilter = .all,
    show_diff_stat: bool = true,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No pull requests",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    approved_success_style: Style = Style.default.withFg(.green),
    changes_danger_style: Style = Style.default.withFg(.red).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Underlying `items` index chosen with Enter or double-click, once.
    pub fn takePicked(self: *PullRequestList) ?usize {
        return rows.take(&self.picked);
    }

    fn matchCount(self: PullRequestList) usize {
        var n: usize = 0;
        for (self.items) |pr| {
            if (self.filter.matches(pr.review)) n += 1;
        }
        return n;
    }

    fn nthIndex(self: PullRequestList, rank: usize) ?usize {
        var seen: usize = 0;
        for (self.items, 0..) |pr, idx| {
            if (!self.filter.matches(pr.review)) continue;
            if (seen == rank) return idx;
            seen += 1;
        }
        return null;
    }

    fn bodyArea(self: PullRequestList, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// `f`/Tab cycles review filter; Enter picks the selected pull request.
    pub fn handleKey(self: *PullRequestList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{}) or key.is(.tab)) {
            self.filter = self.filter.next();
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        const total = self.matchCount();
        if (total == 0) return false;
        if (key.is(.enter)) {
            self.picked = self.nthIndex(@min(self.selected, total - 1));
            return true;
        }
        return rows.handleKey(self, key, total, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *PullRequestList, event: MouseEvent, area: Rect) bool {
        const total = self.matchCount();
        const hit = rows.handleMouse(self, event, self.bodyArea(area), total);
        if (hit == .row and event.clicks == 2) self.picked = self.nthIndex(hit.row);
        return hit != .none;
    }

    pub fn render(self: PullRequestList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const shown = self.matchCount();

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 10, "{s} ({d}/{d})", .{ @tagName(self.filter), shown, self.items.len }, meta, buf);
            rows.cut(hdr, "pull requests", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (shown == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, shown, body);
        while (it.next()) |row| {
            const idx = self.nthIndex(row.index) orelse continue;
            const pr = self.items[idx];
            const current = row.index == @min(self.selected, shown - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const icon, const icon_st = switch (pr.review) {
                .approved => .{ "✓", self.approved_success_style.over(base) },
                .changes_requested => .{ "✗", self.changes_danger_style.over(base) },
                .pending => .{ "◌", self.pending_warning_style.over(base) },
                .draft => .{ "◇", row_meta },
            };

            var rest = rows.left(row.rect, icon, icon_st, buf);
            rest = rows.skip(rest, 1);
            var num_buf: [16]u8 = undefined;
            const num = std.fmt.bufPrint(&num_buf, "#{d}", .{pr.number}) catch "#0";
            rest = rows.column(rest, num, 5, row_meta, buf);

            if (pr.age_ms > 0) {
                var a_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(pr.age_ms, &a_buf), 12, row_meta, buf);
            }
            if (self.show_diff_stat) {
                rest = rows.rightFmt(rest, 12, "-{d}", .{pr.removed}, self.removed_style.over(base), buf);
                rest = rows.rightFmt(rest, 12, "+{d}", .{pr.added}, self.added_style.over(base), buf);
            }
            if (pr.author.len > 0) rest = rows.right(rest, pr.author, 10, row_meta, buf);
            rows.cut(rest, pr.title, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pull request list renders review glyphs, diff stats and cycles filters" {
    var prs: PullRequestList = .{
        .items = &.{
            .{ .number = 142, .title = "add broth timer", .author = "ken", .review = .approved, .added = 48, .removed = 6 },
            .{ .number = 145, .title = "wip split check", .author = "mio", .review = .draft, .added = 19, .removed = 2 },
        },
    };
    try expectRender(
        testing.allocator,
        48,
        3,
        prs,
        \\pull requests                          all (2/2)
        \\✓ #142  add broth timer               ken +48 -6
        \\◇ #145  wip split check               mio +19 -2
        ,
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(prs.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(PrFilter.ready, prs.filter);
    try testing.expect(prs.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), prs.takePicked().?);
    try expectRender(testing.allocator, 0, 0, prs, "");
    try expectRender(testing.allocator, 1, 1, PullRequestList{}, "N");
}
