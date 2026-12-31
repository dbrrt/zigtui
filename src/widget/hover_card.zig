//! `HoverCard`: floating symbol documentation and type-signature popover with
//! scrollable documentation lines and a go-to-type action.

const std = @import("std");
const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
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

pub const HoverCard = struct {
    symbol: []const u8 = "",
    kind_badge: []const u8 = "fn",
    signature: []const u8 = "",
    doc_lines: []const []const u8 = &.{},
    type_target: []const u8 = "",
    scroll: usize = 0,
    goto_type_requested: bool = false,
    show_footer: bool = true,
    borders: BorderSet = .rounded,
    empty_text: []const u8 = "No hover information",
    focused: bool = true,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    title_style: Style = Style.default.withBold(),
    kind_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    sig_info_style: Style = Style.default.withFg(.cyan).withBold(),
    type_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    hint_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeGotoType(self: *HoverCard) bool {
        const g = self.goto_type_requested;
        self.goto_type_requested = false;
        return g;
    }

    pub fn handleKey(self: *HoverCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_footer = !self.show_footer;
            return true;
        }
        if (key.matches('t', .{}) or key.is(.enter)) {
            self.goto_type_requested = true;
            return true;
        }
        const n = self.doc_lines.len;
        if (key.is(.up) or key.matches('k', .{})) {
            self.scroll = if (n > 0) @min(self.scroll, n - 1) -| 1 else 0;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            if (n > 0) {
                const cur: usize = @min(self.scroll, n - 1);
                self.scroll = @min(cur + 1, n - 1);
            }
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *HoverCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const n = self.doc_lines.len;
        if (event.action == .scroll_up) {
            self.scroll = if (n > 0) @min(self.scroll, n - 1) -| 1 else 0;
            return true;
        }
        if (event.action == .scroll_down) {
            if (n > 0) {
                const cur: usize = @min(self.scroll, n - 1);
                self.scroll = @min(cur + 1, n - 1);
            }
            return true;
        }
        if (event.isLeft(.press)) {
            self.goto_type_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: HoverCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var tbuf: [64]u8 = undefined;
        const title_txt = if (self.symbol.len > 0)
            std.fmt.bufPrint(
                &tbuf,
                " {s}{s} ",
                .{ if (self.focused) "◆ " else "", self.symbol },
            ) catch self.symbol
        else
            " hover ";

        const blk: Block = .{
            .title = title_txt,
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
        blk.render(area, buf);

        const inner = blk.innerArea(area);
        if (inner.isEmpty()) return;

        if (self.signature.len == 0 and self.doc_lines.len == 0) {
            rows.cut(rows.rowRect(inner, 0), self.empty_text, meta, buf);
            return;
        }

        const knd_st = self.kind_accent_style.over(self.style);
        const sig_st = self.sig_info_style.over(self.style);
        const typ_st = self.type_success_style.over(self.style);

        var row_idx: u16 = 0;
        if (self.signature.len > 0 and row_idx < inner.height) {
            var srow = rows.rowRect(inner, row_idx);
            if (self.kind_badge.len > 0) {
                var kbuf: [20]u8 = undefined;
                const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{self.kind_badge}) catch "";
                srow = rows.left(srow, ktxt, knd_st, buf);
            }
            rows.cut(srow, self.signature, sig_st, buf);
            row_idx += 1;
        }

        const has_ftr = self.show_footer and inner.height > row_idx + 1;
        const doc_rows: u16 = if (has_ftr) inner.height - row_idx - 1 else inner.height - row_idx;

        const n = self.doc_lines.len;
        const start: usize = if (n > 0) @min(self.scroll, n - 1) else 0;
        var d: u16 = 0;
        while (d < doc_rows and start + d < n) : (d += 1) {
            rows.cut(
                rows.rowRect(inner, row_idx + d),
                self.doc_lines[start + d],
                self.label_style.over(self.style),
                buf,
            );
        }

        if (has_ftr) {
            var frow = rows.rowRect(inner, inner.height - 1);
            const btn = if (self.focused) "[t Go to Type]" else " t Go to Type ";
            frow = rows.rightFmt(
                frow,
                4,
                "{s}",
                .{btn},
                if (self.focused) self.selected_style.over(self.style) else self.hint_style.over(self.style),
                buf,
            );
            if (self.type_target.len > 0) {
                var ybuf: [48]u8 = undefined;
                const ytxt = std.fmt.bufPrint(&ybuf, "type: {s}", .{self.type_target}) catch self.type_target;
                rows.cut(frow, ytxt, typ_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hover card scrolls markdown lines and triggers go-to-type" {
    var hc: HoverCard = .{
        .symbol = "whiskEmulsion",
        .kind_badge = "fn",
        .signature = "fn (temp_c: f32, butter_ml: u16) !Sauce",
        .doc_lines = &.{
            "Emulsifies warm clarified butter into egg yolks.",
            "Returns `error.BrokenSauce` above 64.5C.",
            "Keep whisking steady until ribbon stage.",
        },
        .type_target = "sauce.Sauce",
    };
    try testing.expect(hc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), hc.scroll);
    try testing.expect(hc.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(hc.takeGotoType());
    try testing.expect(hc.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!hc.show_footer);
    try testing.expect(hc.handleMouse(.{ .col = 10, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expect(hc.takeGotoType());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    hc.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, hc, "");
    try expectRender(testing.allocator, 1, 1, HoverCard{}, "╭");
}
