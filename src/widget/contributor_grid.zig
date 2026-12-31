//! `ContributorGrid`: author commit-activity heatmap and ownership share table
//! across directories over a sliding time window.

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

pub const ContributorRow = struct {
    author: []const u8,
    top_dir: []const u8 = "",
    commits: u32 = 0,
    share_pct: u8 = 0,
    weekly_bins: [8]u8 = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
};

pub const ContributorGrid = struct {
    title: []const u8 = "Contributors",
    window_label: []const u8 = "90d",
    contributors: []const ContributorRow = &.{},
    selected: usize = 0,
    filter_requested: ?usize = null,
    show_heatmap: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No contributor activity",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hot_success_style: Style = Style.default.withFg(.green).withBold(),
    mid_info_style: Style = Style.default.withFg(.cyan),
    low_muted_style: Style = Style.default.withDim(),
    dir_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCommits(self: ContributorGrid) u64 {
        var sum: u64 = 0;
        for (self.contributors) |c| {
            sum +|= c.commits;
        }
        return sum;
    }

    pub fn takeFilter(self: *ContributorGrid) ?usize {
        const f = self.filter_requested;
        self.filter_requested = null;
        return f;
    }

    pub fn binGlyph(val: u8) []const u8 {
        if (val == 0) return "·";
        if (val <= 2) return "░";
        if (val <= 6) return "▒";
        if (val <= 12) return "▓";
        return "█";
    }

    pub fn handleKey(self: *ContributorGrid, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_heatmap = !self.show_heatmap;
            return true;
        }
        const n = self.contributors.len;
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
        if (key.is(.enter) or key.matches('f', .{})) {
            self.filter_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ContributorGrid, event: MouseEvent, area: Rect) bool {
        const n = self.contributors.len;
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
            if (next == cur) self.filter_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ContributorGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.contributors.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hot_st = self.hot_success_style.over(self.style);
        const mid_st = self.mid_info_style.over(self.style);
        const low_st = self.low_muted_style.over(self.style);
        const dir_st = self.dir_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s}] {d} commits",
                .{ self.window_label, self.totalCommits() },
                hot_st,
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
            const c = self.contributors[idx];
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
            rem = rows.rightFmt(rem, 4, " {d:>3}c ({d:>2}%)", .{ c.commits, @min(c.share_pct, 100) }, meta, buf);

            var abuf: [24]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, "@{s:<10} ", .{c.author}) catch c.author;
            rem = rows.left(
                rem,
                atxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_heatmap and rem.width >= 9) {
                var bi: u16 = 0;
                while (bi < 8) : (bi += 1) {
                    const v = c.weekly_bins[bi];
                    _ = buf.setCell(
                        rem.x + bi,
                        y,
                        binGlyph(v),
                        if (v > 6) hot_st else if (v > 0) mid_st else low_st,
                    );
                }
                rem = .init(rem.x + 9, y, rem.width - 9, 1);
            }

            if (c.top_dir.len > 0) {
                rows.cut(rem, c.top_dir, dir_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "contributor grid renders weekly activity bins and ownership shares" {
    var cg: ContributorGrid = .{
        .contributors = &.{
            .{ .author = "auguste", .top_dir = "src/sauce/", .commits = 84, .share_pct = 58, .weekly_bins = .{ 4, 8, 14, 9, 11, 16, 12, 10 } },
            .{ .author = "marie", .top_dir = "src/pastry/", .commits = 61, .share_pct = 42, .weekly_bins = .{ 2, 5, 7, 13, 8, 9, 10, 7 } },
        },
    };
    try testing.expectEqual(@as(u64, 145), cg.totalCommits());
    try testing.expect(cg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cg.selected);
    try testing.expect(cg.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expectEqual(@as(?usize, 1), cg.takeFilter());
    try testing.expect(cg.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!cg.show_heatmap);
    try testing.expect(cg.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cg, "");
    try expectRender(testing.allocator, 1, 1, ContributorGrid{}, "N");
}
