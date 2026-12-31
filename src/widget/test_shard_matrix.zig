//! `TestShardMatrix`: parallel test-shard balance bars comparing shard wall
//! times, test counts, mean duration marker, and straggler skew.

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

pub const TestShardRow = struct {
    shard_id: []const u8,
    wall_ms: u32 = 0,
    test_count: u16 = 0,
    failed_count: u16 = 0,
};

pub const TestShardMatrix = struct {
    title: []const u8 = "Test Shard Balance",
    skew_warn_pct: u8 = 25,
    shards: []const TestShardRow = &.{},
    selected: usize = 0,
    rebalance_requested: ?usize = null,
    show_test_counts: bool = true,
    show_skew_badges: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No parallel test shards",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    balanced_success_style: Style = Style.default.withFg(.green),
    skew_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    stat_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn meanWallMs(self: TestShardMatrix) u64 {
        const n = self.shards.len;
        if (n == 0) return 0;
        var sum: u64 = 0;
        for (self.shards) |sh| sum +|= sh.wall_ms;
        return sum / n;
    }

    pub fn maxWallMs(self: TestShardMatrix) u32 {
        var mx: u32 = 0;
        for (self.shards) |sh| {
            if (sh.wall_ms > mx) mx = sh.wall_ms;
        }
        return mx;
    }

    pub fn skewPct(self: TestShardMatrix) u32 {
        const mean = self.meanWallMs();
        if (mean == 0) return 0;
        const mx: u64 = self.maxWallMs();
        if (mx <= mean) return 0;
        return @intCast(@min(((mx - mean) * 100) / mean, 999));
    }

    pub fn takeRebalance(self: *TestShardMatrix) ?usize {
        const r = self.rebalance_requested;
        self.rebalance_requested = null;
        return r;
    }

    pub fn handleKey(self: *TestShardMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_test_counts = !self.show_test_counts;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_skew_badges = !self.show_skew_badges;
            return true;
        }
        const n = self.shards.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.rebalance_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TestShardMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.shards.len;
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
            if (next == cur) self.rebalance_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TestShardMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.shards.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const bal_st = self.balanced_success_style.over(self.style);
        const skw_st = self.skew_warning_style.over(self.style);
        const fal_st = self.fail_danger_style.over(self.style);
        const st_st = self.stat_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const mx_ms: u64 = @max(self.maxWallMs(), 1);
        const mean_ms: u64 = self.meanWallMs();
        const skew = self.skewPct();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "max {d}ms · +{d}% skew",
                .{ mx_ms, skew },
                if (skew >= self.skew_warn_pct) skw_st else bal_st,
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
            const sh = self.shards[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_straggler = (sh.wall_ms == self.maxWallMs()) and (skew >= self.skew_warn_pct);
            const row_st = if (sh.failed_count > 0) fal_st else if (is_straggler) skw_st else bal_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_skew_badges) {
                const badge: []const u8 = if (sh.failed_count > 0)
                    " [✕FAIL]"
                else if (is_straggler)
                    " [!STRG]"
                else
                    " [✓BAL] ";
                rem = rows.right(rem, badge, 6, row_st, buf);
            }
            if (self.show_test_counts) {
                rem = rows.rightFmt(rem, 6, " {d:>3}t", .{sh.test_count}, st_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d:>4}ms", .{sh.wall_ms}, row_st, buf);

            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s:<7} ", .{sh.shard_id}) catch sh.shard_id;
            rem = rows.left(
                rem,
                stxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width < 4) continue;
            const filled: u16 = @intCast((@as(u64, sh.wall_ms) * rem.width) / mx_ms);
            const mean_x: u16 = @intCast(@min((mean_ms * rem.width) / mx_ms, rem.width - 1));
            var cx: u16 = 0;
            while (cx < rem.width) : (cx += 1) {
                if (cx == mean_x) {
                    _ = buf.setCell(rem.x + cx, y, "│", st_st);
                } else if (cx < filled) {
                    _ = buf.setCell(rem.x + cx, y, "█", row_st);
                } else {
                    _ = buf.setCell(rem.x + cx, y, "░", trk_st);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "test shard matrix calculates straggler skew and toggles count and skew badges" {
    var ts: TestShardMatrix = .{
        .title = "Shards: bistro-ci",
        .shards = &.{
            .{ .shard_id = "shard-1", .wall_ms = 1000, .test_count = 120 },
            .{ .shard_id = "shard-2", .wall_ms = 1800, .test_count = 145 },
        },
    };
    try testing.expectEqual(@as(u64, 1400), ts.meanWallMs());
    try testing.expectEqual(@as(u32, 28), ts.skewPct());
    try testing.expect(ts.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ts.selected);
    try testing.expect(ts.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), ts.takeRebalance());
    try testing.expect(ts.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!ts.show_test_counts);
    try testing.expect(ts.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ts.show_skew_badges);
    try testing.expect(ts.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ts.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ts.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ts, "");
    try expectRender(testing.allocator, 1, 1, TestShardMatrix{}, "N");
}
