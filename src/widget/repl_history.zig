//! `ReplHistory`: interactive evaluation history pairing numbered input
//! expressions with pretty-printed return values, errors, and inferred types.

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

pub const ReplEvalEntry = struct {
    seq: u32 = 1,
    expr: []const u8,
    result: []const u8 = "",
    type_name: []const u8 = "",
    is_error: bool = false,
};

pub const ReplHistory = struct {
    title: []const u8 = "REPL History",
    entries: []const ReplEvalEntry = &.{},
    selected: usize = 0,
    recall_requested: ?usize = null,
    show_types: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No evaluated expressions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    prompt_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    val_success_style: Style = Style.default.withFg(.green).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn errorCount(self: ReplHistory) usize {
        var count: usize = 0;
        for (self.entries) |en| {
            if (en.is_error) count += 1;
        }
        return count;
    }

    pub fn takeRecall(self: *ReplHistory) ?usize {
        const r = self.recall_requested;
        self.recall_requested = null;
        return r;
    }

    pub fn handleKey(self: *ReplHistory, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_types = !self.show_types;
            return true;
        }
        const n = self.entries.len;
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
        if (key.is(.enter) or key.matches('y', .{})) {
            self.recall_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ReplHistory, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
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
            if (next == cur) self.recall_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ReplHistory, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const prm_st = self.prompt_accent_style.over(self.style);
        const val_st = self.val_success_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);
        const typ_st = self.type_info_style.over(self.style);

        const err_n = self.errorCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} evals ({d} err)",
                .{ n, err_n },
                if (err_n > 0) err_st else val_st,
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
            const en = self.entries[idx];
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
            if (self.show_types and en.type_name.len > 0) {
                rem = rows.rightFmt(rem, 4, " : {s}", .{en.type_name}, typ_st, buf);
            }

            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "[${d}] ", .{en.seq}) catch "[$1] ";
            rem = rows.left(rem, stxt, prm_st, buf);

            rem = rows.left(
                rem,
                en.expr,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rem = rows.left(rem, " => ", meta, buf);
            rows.cut(rem, en.result, if (en.is_error) err_st else val_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "repl history tracks evaluation errors and recalls selected expressions" {
    var rh: ReplHistory = .{
        .entries = &.{
            .{ .seq = 1, .expr = "brix(1200, 540)", .result = "14.8", .type_name = "f32" },
            .{ .seq = 2, .expr = "whisk(68.0)", .result = "error.BrokenSauce", .type_name = "anyerror", .is_error = true },
            .{ .seq = 3, .expr = "Course.dessert", .result = ".dessert", .type_name = "Course" },
        },
    };
    try testing.expectEqual(@as(usize, 1), rh.errorCount());
    try testing.expect(rh.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rh.selected);
    try testing.expect(rh.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rh.takeRecall());
    try testing.expect(rh.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!rh.show_types);
    try testing.expect(rh.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), rh.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rh.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rh, "");
    try expectRender(testing.allocator, 1, 1, ReplHistory{}, "N");
}
