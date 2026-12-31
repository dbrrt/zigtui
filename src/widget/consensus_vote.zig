//! `ConsensusVote`: ensemble / multi-agent debate tally card comparing
//! candidate answers, vote counts, judge scores, and quorum status.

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

pub const VoteCandidate = struct {
    agent: []const u8,
    answer: []const u8,
    votes: u16 = 0,
    judge_score: f64 = 0,
};

pub const ConsensusVote = struct {
    title: []const u8 = "Consensus Vote",
    quorum_required: u16 = 3,
    candidates: []const VoteCandidate = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No ensemble candidates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    quorum_success_style: Style = Style.default.withFg(.green).withBold(),
    split_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    vote_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanScore(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    pub fn totalVotes(self: ConsensusVote) u32 {
        var sum: u32 = 0;
        for (self.candidates) |c| sum += c.votes;
        return sum;
    }

    pub fn leaderIndex(self: ConsensusVote) usize {
        if (self.candidates.len == 0) return 0;
        var best: usize = 0;
        var best_v = self.candidates[0].votes;
        var best_s = cleanScore(self.candidates[0].judge_score);
        for (self.candidates[1..], 1..) |c, idx| {
            const sc = cleanScore(c.judge_score);
            if (c.votes > best_v or (c.votes == best_v and sc > best_s)) {
                best = idx;
                best_v = c.votes;
                best_s = sc;
            }
        }
        return best;
    }

    pub fn hasQuorum(self: ConsensusVote) bool {
        if (self.candidates.len == 0) return false;
        const req = @max(@as(u16, 1), self.quorum_required);
        return self.candidates[self.leaderIndex()].votes >= req;
    }

    pub fn handleKey(self: *ConsensusVote, key: Key) bool {
        const n = self.candidates.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ConsensusVote, event: MouseEvent, area: Rect) bool {
        const n = self.candidates.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ConsensusVote, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.candidates.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const leader = self.leaderIndex();
        const quorum = self.hasQuorum();
        const tot_v = @max(@as(u32, 1), self.totalVotes());

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const q_st = if (quorum)
                self.quorum_success_style.over(self.style)
            else
                self.split_warning_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} ({d}/{d})",
                .{
                    if (quorum) "✓ QUORUM" else "~ SPLIT",
                    self.candidates[leader].votes,
                    @max(@as(u16, 1), self.quorum_required),
                },
                q_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) curTop(sel, vis) else 0;
        const trk_st = self.track_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const c = self.candidates[idx];
            const is_sel = (idx == sel) and self.focused;
            const is_win = idx == leader;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 1) continue;

            const row_st = if (is_win and quorum)
                self.quorum_success_style.over(self.style)
            else if (is_win)
                self.split_warning_style.over(self.style)
            else
                self.vote_accent_style.over(self.style);

            _ = buf.setCell(body.x + 1, y, if (is_win) thenGlyph(quorum) else "·", row_st);
            if (body.width <= 3) continue;

            var rem: Rect = .init(body.x + 3, y, body.width - 3, 1);
            var jbuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{d}v j:{s}",
                .{ c.votes, format.compact(cleanScore(c.judge_score), &jbuf) },
                row_st,
                buf,
            );

            if (rem.width >= 18) {
                const bar_w: u16 = 6;
                const filled: u16 = @intCast((@as(u32, c.votes) * bar_w) / tot_v);
                var bc: u16 = 0;
                while (bc < bar_w) : (bc += 1) {
                    _ = buf.setCell(
                        rem.right() - bar_w - 1 + bc,
                        y,
                        if (bc < filled) "█" else "░",
                        if (bc < filled) row_st else trk_st,
                    );
                }
                rem.width -|= bar_w + 1;
            }

            var abuf: [24]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, "@{s}: ", .{c.agent}) catch c.agent;
            rem = rows.left(rem, atxt, meta, buf);
            rows.cut(
                rem,
                c.answer,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }

    fn curTop(sel: usize, vis: usize) usize {
        return sel - vis + 1;
    }

    fn thenGlyph(quorum: bool) []const u8 {
        return if (quorum) "✓" else "▸";
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "consensus vote identifies leader and evaluates quorum threshold" {
    var cv: ConsensusVote = .{
        .title = "Sauce Debate",
        .quorum_required = 3,
        .candidates = &.{
            .{ .agent = "chef_a", .answer = "Beurre blanc + chives", .votes = 3, .judge_score = 0.93 },
            .{ .agent = "chef_b", .answer = "Saffron veloute", .votes = 1, .judge_score = 0.81 },
            .{ .agent = "chef_c", .answer = "Lemon brown butter", .votes = 1, .judge_score = 0.77 },
        },
    };
    try testing.expectEqual(@as(u32, 5), cv.totalVotes());
    try testing.expectEqual(@as(usize, 0), cv.leaderIndex());
    try testing.expect(cv.hasQuorum());
    try testing.expect(cv.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cv.selected);
    try testing.expect(cv.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 50, 5)));
    try testing.expectEqual(@as(usize, 2), cv.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 5));
    defer buf.deinit();
    cv.render(.init(0, 0, 50, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cv, "");
    try expectRender(testing.allocator, 1, 1, ConsensusVote{}, "N");
}
