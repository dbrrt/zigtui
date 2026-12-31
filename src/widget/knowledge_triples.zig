//! `KnowledgeTriples`: extracted `(subject, predicate, object)` knowledge-graph
//! facts table displaying confidence scores and source-document jump requests.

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

pub const KnowledgeTriple = struct {
    subject: []const u8,
    predicate: []const u8,
    object: []const u8,
    confidence: f64 = 1.0,
    source: []const u8 = "",
};

pub const KnowledgeTriples = struct {
    title: []const u8 = "Knowledge Triples",
    triples: []const KnowledgeTriple = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_source: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No extracted triples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    subject_info_style: Style = Style.default.withFg(.cyan).withBold(),
    predicate_accent_style: Style = Style.default.withFg(.magenta),
    object_success_style: Style = Style.default.withFg(.green),
    low_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanConf(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.0;
    }

    pub fn takeJump(self: *KnowledgeTriples) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn meanConfidence(self: KnowledgeTriples) f64 {
        if (self.triples.len == 0) return 0;
        var sum: f64 = 0;
        for (self.triples) |t| sum += cleanConf(t.confidence);
        return sum / @as(f64, @floatFromInt(self.triples.len));
    }

    pub fn handleKey(self: *KnowledgeTriples, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_source = !self.show_source;
            return true;
        }
        const n = self.triples.len;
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
        if (key.is(.enter)) {
            self.jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *KnowledgeTriples, event: MouseEvent, area: Rect) bool {
        const n = self.triples.len;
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
            if (next == cur) self.jump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: KnowledgeTriples, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.triples.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var cbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} facts avg:{s}",
                .{ n, format.compact(self.meanConfidence(), &cbuf) },
                self.object_success_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const sub_st = self.subject_info_style.over(self.style);
        const pred_st = self.predicate_accent_style.over(self.style);
        const obj_st = self.object_success_style.over(self.style);
        const warn_st = self.low_warning_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tr = self.triples[idx];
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
            const cf = cleanConf(tr.confidence);
            var fbuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{s}",
                .{format.compact(cf, &fbuf)},
                if (cf < 0.75) warn_st else meta,
                buf,
            );
            if (self.show_source and tr.source.len > 0) {
                rem = rows.rightFmt(rem, 4, "[{s}] ", .{tr.source}, meta, buf);
            }

            var sbuf: [36]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "({s}) ", .{tr.subject}) catch tr.subject;
            rem = rows.left(
                rem,
                stxt,
                if (is_sel) self.selected_style.over(self.style) else sub_st,
                buf,
            );

            var pbuf: [36]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "-{s}-> ", .{tr.predicate}) catch tr.predicate;
            rem = rows.left(rem, ptxt, pred_st, buf);

            rows.cut(
                rem,
                tr.object,
                if (is_sel) self.selected_style.over(self.style) else if (cf < 0.75) self.label_style.over(self.style) else obj_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "knowledge triples computes mean confidence and emits source jump requests" {
    var kt: KnowledgeTriples = .{
        .title = "Culinary Graph Facts",
        .triples = &.{
            .{ .subject = "Hollandaise", .predicate = "emulsifies", .object = "Egg Yolk + Butter", .confidence = 0.98, .source = "ch4:p12" },
            .{ .subject = "Bearnaise", .predicate = "derives_from", .object = "Hollandaise", .confidence = 0.95, .source = "ch4:p19" },
            .{ .subject = "Tarragon", .predicate = "flavors", .object = "Bearnaise", .confidence = 0.71, .source = "ch4:p20" },
        },
    };
    try testing.expect(kt.meanConfidence() > 0.85);
    try testing.expect(kt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), kt.selected);
    try testing.expect(kt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), kt.takeJump());
    try testing.expect(kt.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!kt.show_source);
    try testing.expect(kt.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), kt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    kt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, kt, "");
    try expectRender(testing.allocator, 1, 1, KnowledgeTriples{}, "N");
}
