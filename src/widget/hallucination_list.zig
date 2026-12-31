//! `HallucinationList`: claim-by-claim faithfulness audit flagging unsupported
//! or contradicted spans against retrieved evidence passages.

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

pub const ClaimVerdict = enum {
    faithful,
    partial,
    contradicted,
    unsupported,
};

pub const AuditedClaim = struct {
    span: []const u8,
    verdict: ClaimVerdict = .faithful,
    evidence: []const u8 = "",
};

pub const HallucinationList = struct {
    title: []const u8 = "Faithfulness Audit",
    claims: []const AuditedClaim = &.{},
    selected: usize = 0,
    show_evidence: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No audited claims",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    faithful_success_style: Style = Style.default.withFg(.green).withBold(),
    partial_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    flagged_danger_style: Style = Style.default.withFg(.red).withBold(),
    evidence_accent_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn flaggedCount(self: HallucinationList) usize {
        var count: usize = 0;
        for (self.claims) |c| {
            if (c.verdict == .contradicted or c.verdict == .unsupported) count += 1;
        }
        return count;
    }

    pub fn faithfulnessPct(self: HallucinationList) u32 {
        if (self.claims.len == 0) return 100;
        var ok: usize = 0;
        for (self.claims) |c| {
            if (c.verdict == .faithful) ok += 1;
        }
        return @intCast((ok * 100) / self.claims.len);
    }

    pub fn verdictBadge(v: ClaimVerdict) []const u8 {
        return switch (v) {
            .faithful => "[✓ FAITHFUL] ",
            .partial => "[~ PARTIAL ] ",
            .contradicted => "[✕ CONTRAD.] ",
            .unsupported => "[✕ UNSUPP. ] ",
        };
    }

    pub fn handleKey(self: *HallucinationList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_evidence = !self.show_evidence;
            return true;
        }
        const n = self.claims.len;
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
        return false;
    }

    pub fn handleMouse(self: *HallucinationList, event: MouseEvent, area: Rect) bool {
        const n = self.claims.len;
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
            const has_ftr = self.show_evidence and body.height > 1 and self.claims[cur].evidence.len > 0;
            const list_h: u16 = body.height -| @intFromBool(has_ftr);
            const list_area: Rect = .init(body.x, body.y, body.width, list_h);
            if (!list_area.contains(event.position())) return false;
            const vis: usize = list_area.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - list_area.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: HallucinationList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.claims.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const flags = self.flaggedCount();
        const ok_st = self.faithful_success_style.over(self.style);
        const warn_st = self.partial_warning_style.over(self.style);
        const bad_st = self.flagged_danger_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}% faithful ({d} flag)",
                .{ self.faithfulnessPct(), flags },
                if (flags > 0) bad_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const has_ftr = self.show_evidence and body.height > 1 and self.claims[sel].evidence.len > 0;
        const list_h: u16 = body.height -| @intFromBool(has_ftr);
        const list_area: Rect = .init(body.x, body.y, body.width, list_h);

        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < list_area.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cl = self.claims[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 2) continue;

            var rem: Rect = .init(list_area.x + 2, y, list_area.width - 2, 1);
            const v_st = switch (cl.verdict) {
                .faithful => ok_st,
                .partial => warn_st,
                .contradicted, .unsupported => bad_st,
            };
            rem = rows.left(rem, verdictBadge(cl.verdict), v_st, buf);
            rows.cut(
                rem,
                cl.span,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }

        if (has_ftr) {
            var ftr = rows.rowRect(body, body.height - 1);
            const ev_st = self.evidence_accent_style.over(self.style);
            ftr = rows.left(ftr, "  ▸ Evidence: ", ev_st, buf);
            rows.cut(ftr, self.claims[sel].evidence, ev_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hallucination list flags unsupported and contradicted spans" {
    var hl: HallucinationList = .{
        .title = "Faithfulness Audit",
        .claims = &.{
            .{ .span = "Egg yolks thicken custard between 79C and 83C", .verdict = .faithful, .evidence = "doc#2: Creme anglaise thickens at 80-82C" },
            .{ .span = "Boil custard briskly for 4 minutes to set", .verdict = .contradicted, .evidence = "doc#2: Never exceed 85C or proteins curdle" },
            .{ .span = "Add 2g xanthan per liter in traditional French recipes", .verdict = .unsupported, .evidence = "No retrieved passage mentions hydrocolloids" },
        },
    };
    try testing.expectEqual(@as(usize, 2), hl.flaggedCount());
    try testing.expectEqual(@as(u32, 33), hl.faithfulnessPct());
    try testing.expect(hl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), hl.selected);
    try testing.expect(hl.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!hl.show_evidence);
    try testing.expect(hl.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 2), hl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    hl.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, hl, "");
    try expectRender(testing.allocator, 1, 1, HallucinationList{}, "N");
}
