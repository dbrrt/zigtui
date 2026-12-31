//! `PairwiseArena`: blind A/B model response duel pane supporting `Left`,
//! `Tie`, and `Right` vote keys alongside hidden/revealed model Elo ratings.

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

pub const ArenaVote = enum {
    none,
    left,
    tie,
    right,
};

pub const PairwiseArena = struct {
    title: []const u8 = "Pairwise Arena",
    prompt: []const u8 = "",
    left_response: []const u8 = "",
    right_response: []const u8 = "",
    left_model: []const u8 = "claude-opus-4",
    right_model: []const u8 = "gpt-5",
    left_elo: u16 = 1280,
    right_elo: u16 = 1265,
    vote: ArenaVote = .none,
    show_models: bool = false,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    win_success_style: Style = Style.default.withFg(.green).withBold(),
    tie_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    model_info_style: Style = Style.default.withFg(.cyan).withBold(),
    prompt_accent_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn voteLabel(v: ArenaVote) []const u8 {
        return switch (v) {
            .none => "[1:Left  2:Tie  3:Right]",
            .left => "[✓ VOTE: LEFT WINS]",
            .tie => "[= VOTE: TIE]",
            .right => "[✓ VOTE: RIGHT WINS]",
        };
    }

    pub fn handleKey(self: *PairwiseArena, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.left) or key.matches('1', .{}) or key.matches('a', .{})) {
            self.vote = .left;
            self.show_models = true;
            return true;
        }
        if (key.matches('=', .{}) or key.matches('2', .{}) or key.matches('t', .{})) {
            self.vote = .tie;
            self.show_models = true;
            return true;
        }
        if (key.is(.right) or key.matches('3', .{}) or key.matches('b', .{})) {
            self.vote = .right;
            self.show_models = true;
            return true;
        }
        if (key.matches('v', .{})) {
            self.show_models = !self.show_models;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PairwiseArena, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        const rel_x = event.col - area.x;
        const third = @max(area.width / 3, 1);
        if (rel_x < third) {
            self.vote = .left;
        } else if (rel_x >= area.width -| third) {
            self.vote = .right;
        } else {
            self.vote = .tie;
        }
        self.show_models = true;
        return true;
    }

    fn renderWrappedCol(col_area: Rect, text: []const u8, st: Style, buf: *Buffer) void {
        if (col_area.isEmpty() or text.len == 0) return;
        const w: usize = col_area.width;
        var pos: usize = 0;
        var r: u16 = 0;
        while (r < col_area.height and pos < text.len) : (r += 1) {
            while (pos < text.len and text[pos] == ' ') pos += 1;
            if (pos >= text.len) break;
            const nl = std.mem.indexOfScalarPos(u8, text, pos, '\n') orelse text.len;
            const avail = @min(nl - pos, w);
            rows.cut(.init(col_area.x, col_area.y + r, col_area.width, 1), text[pos .. pos + avail], st, buf);
            pos += avail;
            if (pos < text.len and text[pos] == '\n') pos += 1;
        }
    }

    pub fn render(self: PairwiseArena, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const win_st = self.win_success_style.over(self.style);
        const tie_st = self.tie_warning_style.over(self.style);
        const mdl_st = self.model_info_style.over(self.style);
        const brd_st = self.border_style.over(self.style);

        if (area.height == 1) {
            var line = rows.rowRect(area, 0);
            line = rows.left(
                line,
                if (self.focused) "◆ " else "  ",
                if (self.focused) self.selected_style.over(self.style) else meta,
                buf,
            );
            rows.cut(line, voteLabel(self.vote), if (self.vote == .tie) tie_st else if (self.vote == .none) meta else win_st, buf);
            return;
        }

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}",
                .{voteLabel(self.vote)},
                switch (self.vote) {
                    .none => meta,
                    .tie => tie_st,
                    .left, .right => win_st,
                },
                buf,
            );
            hdr = rows.left(
                hdr,
                if (self.focused) "◆ " else "  ",
                if (self.focused) self.selected_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        var body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        if (self.prompt.len > 0 and body.height > 2) {
            var prow = rows.rowRect(body, 0);
            prow = rows.left(prow, "Q: ", meta, buf);
            rows.cut(prow, self.prompt, self.prompt_accent_style.over(self.style), buf);
            body = rows.below(body, 1);
        }
        if (body.isEmpty()) return;

        const sep_w: u16 = if (body.width >= 7) 3 else 0;
        const left_w: u16 = if (sep_w > 0) (body.width - sep_w) / 2 else body.width;
        const right_w: u16 = if (sep_w > 0) body.width - sep_w - left_w else 0;

        if (sep_w > 0) {
            var r: u16 = 0;
            while (r < body.height) : (r += 1) {
                _ = buf.setCell(body.x + left_w + 1, body.y + r, "│", brd_st);
            }
        }

        var lbuf: [48]u8 = undefined;
        const l_hdr = if (self.show_models)
            std.fmt.bufPrint(&lbuf, "{s}{s} ({d})", .{
                if (self.vote == .left) "✓ " else "",
                self.left_model,
                self.left_elo,
            }) catch self.left_model
        else if (self.vote == .left)
            "✓ Model A [BLIND]"
        else
            "Model A [BLIND]";

        rows.cut(
            .init(body.x, body.y, left_w, 1),
            l_hdr,
            if (self.vote == .left) win_st else mdl_st,
            buf,
        );

        if (right_w > 0) {
            const rx = body.x + left_w + sep_w;
            var rbuf: [48]u8 = undefined;
            const r_hdr = if (self.show_models)
                std.fmt.bufPrint(&rbuf, "{s}{s} ({d})", .{
                    if (self.vote == .right) "✓ " else "",
                    self.right_model,
                    self.right_elo,
                }) catch self.right_model
            else if (self.vote == .right)
                "✓ Model B [BLIND]"
            else
                "Model B [BLIND]";

            rows.cut(
                .init(rx, body.y, right_w, 1),
                r_hdr,
                if (self.vote == .right) win_st else mdl_st,
                buf,
            );

            if (body.height > 1) {
                renderWrappedCol(
                    .init(rx, body.y + 1, right_w, body.height - 1),
                    self.right_response,
                    self.label_style.over(self.style),
                    buf,
                );
            }
        }

        if (body.height > 1) {
            renderWrappedCol(
                .init(body.x, body.y + 1, left_w, body.height - 1),
                self.left_response,
                self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pairwise arena records duel vote and reveals elo ratings" {
    var pa: PairwiseArena = .{
        .title = "Pairwise Arena",
        .prompt = "Best fat for searing dry-aged ribeye?",
        .left_response = "Clarified beef tallow: 215C smoke point and beefy aroma.",
        .right_response = "Avocado oil first, then baste with cultured butter & thyme.",
    };
    try testing.expectEqual(ArenaVote.none, pa.vote);
    try testing.expect(!pa.show_models);
    try testing.expect(pa.handleKey(.{ .code = .left }));
    try testing.expectEqual(ArenaVote.left, pa.vote);
    try testing.expect(pa.show_models);
    try testing.expect(pa.handleMouse(.{ .col = 48, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(ArenaVote.right, pa.vote);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    pa.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, pa, "");
    try expectRender(testing.allocator, 1, 1, pa, "◆");
}
