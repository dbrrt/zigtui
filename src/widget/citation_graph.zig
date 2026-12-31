//! `CitationGraph`: grounding network linking generated answer claims on the
//! left to supporting retrieved source passages on the right.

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

pub const ClaimLink = struct {
    claim: []const u8,
    source_id: []const u8 = "",
    passage: []const u8 = "",
    grounded: bool = true,
};

pub const CitationGraph = struct {
    title: []const u8 = "Citation Grounding",
    links: []const ClaimLink = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No claim citations",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    grounded_success_style: Style = Style.default.withFg(.green).withBold(),
    ungrounded_danger_style: Style = Style.default.withFg(.red).withBold(),
    source_accent_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn groundedCount(self: CitationGraph) usize {
        var count: usize = 0;
        for (self.links) |l| {
            if (l.grounded) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *CitationGraph, key: Key) bool {
        const n = self.links.len;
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

    pub fn handleMouse(self: *CitationGraph, event: MouseEvent, area: Rect) bool {
        const n = self.links.len;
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

    pub fn render(self: CitationGraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.links.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_n = self.groundedCount();
        const ok_st = self.grounded_success_style.over(self.style);
        const bad_st = self.ungrounded_danger_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} grounded",
                .{ ok_n, n },
                if (ok_n == n) ok_st else bad_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const src_st = self.source_accent_style.over(self.style);
        const brd_st = self.border_style.over(self.style);

        const usable_w: u16 = body.width -| 2;
        const edge_w: u16 = if (usable_w >= 16) 5 else 0;
        const left_w: u16 = if (edge_w > 0) (usable_w - edge_w) / 2 else usable_w;
        const right_w: u16 = if (edge_w > 0) usable_w - edge_w - left_w else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const lnk = self.links[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            rows.cut(
                .init(body.x + 2, y, left_w, 1),
                lnk.claim,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (edge_w > 0) {
                const ex = body.x + 2 + left_w;
                _ = rows.left(
                    .init(ex, y, edge_w, 1),
                    if (lnk.grounded) " ──▸ " else " ──✕ ",
                    if (lnk.grounded) brd_st else bad_st,
                    buf,
                );
                var right_rect: Rect = .init(ex + edge_w, y, right_w, 1);
                if (!lnk.grounded) {
                    rows.cut(right_rect, "[UNSUPPORTED]", bad_st, buf);
                } else {
                    if (lnk.source_id.len > 0) {
                        var sbuf: [24]u8 = undefined;
                        const stxt = std.fmt.bufPrint(&sbuf, "[{s}] ", .{lnk.source_id}) catch lnk.source_id;
                        right_rect = rows.left(right_rect, stxt, src_st, buf);
                    }
                    rows.cut(right_rect, lnk.passage, ok_st, buf);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "citation graph links grounded claims to passages and flags unsupported spans" {
    var cg: CitationGraph = .{
        .title = "Answer Grounding",
        .links = &.{
            .{ .claim = "Duck confit cures 24h in salt", .source_id = "doc#4", .passage = "Cure legs 24-36h with thyme", .grounded = true },
            .{ .claim = "Poach gently in fat at 90C", .source_id = "doc#7", .passage = "Submerge in duck fat at 88-92C", .grounded = true },
            .{ .claim = "Finish under 320C salamander", .grounded = false },
        },
    };
    try testing.expectEqual(@as(usize, 2), cg.groundedCount());
    try testing.expect(cg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cg.selected);
    try testing.expect(cg.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), cg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cg, "");
    try expectRender(testing.allocator, 1, 1, CitationGraph{}, "N");
}
