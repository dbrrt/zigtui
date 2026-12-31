//! `CloneDetector`: duplicate code-block pairs pairing token similarity score,
//! file line spans, and side-by-side snippet comparison.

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

pub const ClonePair = struct {
    left_loc: []const u8,
    right_loc: []const u8,
    similarity_pct: f32 = 100.0,
    tokens: u16 = 0,
    left_snippet: []const u8 = "",
    right_snippet: []const u8 = "",
};

pub const CloneDetector = struct {
    title: []const u8 = "Clone Detector",
    pairs: []const ClonePair = &.{},
    selected: usize = 0,
    merge_requested: ?usize = null,
    show_snippets: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No duplicate blocks detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    exact_danger_style: Style = Style.default.withFg(.red).withBold(),
    near_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    token_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPct(v: f32) f32 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 100.0) else 0.0;
    }

    pub fn exactCount(self: CloneDetector) usize {
        var count: usize = 0;
        for (self.pairs) |p| {
            if (cleanPct(p.similarity_pct) >= 95.0) count += 1;
        }
        return count;
    }

    pub fn takeMerge(self: *CloneDetector) ?usize {
        const m = self.merge_requested;
        self.merge_requested = null;
        return m;
    }

    pub fn handleKey(self: *CloneDetector, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_snippets = !self.show_snippets;
            return true;
        }
        const n = self.pairs.len;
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
        if (key.is(.enter) or key.matches('m', .{})) {
            self.merge_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CloneDetector, event: MouseEvent, area: Rect) bool {
        const n = self.pairs.len;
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
            const after_hdr = rows.below(area, @intFromBool(has_hdr));
            const has_snip = self.show_snippets and after_hdr.height > 1;
            const list_h: u16 = if (has_snip) after_hdr.height - 1 else after_hdr.height;
            const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.merge_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CloneDetector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.pairs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const exc_st = self.exact_danger_style.over(self.style);
        const nr_st = self.near_warning_style.over(self.style);
        const loc_st = self.loc_info_style.over(self.style);
        const tok_st = self.token_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} clones ({d} >=95%)",
                .{ n, self.exactCount() },
                nr_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_snip = self.show_snippets and after_hdr.height > 1;
        const list_h: u16 = if (has_snip) after_hdr.height - 1 else after_hdr.height;
        const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.pairs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = cleanPct(p.similarity_pct);
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d:>3}tok", .{p.tokens}, tok_st, buf);

            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "[{d:>3.0}%] ", .{pct}) catch "[100%] ";
            rem = rows.left(rem, stxt, if (pct >= 95.0) exc_st else nr_st, buf);

            var pair_buf: [96]u8 = undefined;
            const pair_txt = std.fmt.bufPrint(&pair_buf, "{s} <-> {s}", .{ p.left_loc, p.right_loc }) catch p.left_loc;
            rows.cut(
                rem,
                pair_txt,
                if (is_sel) self.selected_style.over(self.style) else loc_st,
                buf,
            );
        }

        if (has_snip) {
            const sp = self.pairs[sel];
            const sy = after_hdr.y + list_h;
            const half: u16 = after_hdr.width / 2;
            if (half > 2) {
                var lrect: Rect = .init(after_hdr.x, sy, half, 1);
                lrect = rows.left(lrect, "A: ", meta, buf);
                rows.cut(lrect, sp.left_snippet, self.label_style.over(self.style), buf);

                const rw: u16 = after_hdr.width - half;
                var rrect: Rect = .init(after_hdr.x + half, sy, rw, 1);
                rrect = rows.left(rrect, " │ B: ", meta, buf);
                rows.cut(rrect, sp.right_snippet, self.label_style.over(self.style), buf);
            } else {
                rows.cut(.init(after_hdr.x, sy, after_hdr.width, 1), sp.left_snippet, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "clone detector ranks high-similarity pairs and renders side-by-side snippets" {
    var cd: CloneDetector = .{
        .pairs = &.{
            .{
                .left_loc = "hollandaise.zig:14..28",
                .right_loc = "bearnaise.zig:19..33",
                .similarity_pct = 97.0,
                .tokens = 86,
                .left_snippet = "whisk(yolks, lemon_ml)",
                .right_snippet = "whisk(yolks, vinegar_ml)",
            },
            .{
                .left_loc = "stock.zig:40..52",
                .right_loc = "broth.zig:22..34",
                .similarity_pct = 84.0,
                .tokens = 61,
                .left_snippet = "simmer(bones, 240)",
                .right_snippet = "simmer(mirepoix, 90)",
            },
        },
    };
    try testing.expectEqual(@as(usize, 1), cd.exactCount());
    try testing.expect(cd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cd.selected);
    try testing.expect(cd.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cd.takeMerge());
    try testing.expect(cd.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!cd.show_snippets);
    try testing.expect(cd.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cd.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cd.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cd, "");
    try expectRender(testing.allocator, 1, 1, CloneDetector{}, "N");
}
