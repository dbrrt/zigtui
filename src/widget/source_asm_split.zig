//! `SourceAsmSplit`: interleaved and side-by-side source-to-instruction pane
//! highlighting corresponding machine instructions on cursor move.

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

pub const SourceAsmPair = struct {
    src_line: u32,
    source_text: []const u8,
    pc_offset: []const u8,
    asm_text: []const u8,
    is_pc: bool = false,
};

pub const SourceAsmSplit = struct {
    function_name: []const u8 = "fn main",
    pairs: []const SourceAsmPair = &.{},
    selected: usize = 0,
    breakpoint_requested: ?usize = null,
    show_side_by_side: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No disassembly mapping",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pc_success_style: Style = Style.default.withFg(.green).withBold(),
    line_info_style: Style = Style.default.withFg(.cyan),
    asm_accent_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeBreakpoint(self: *SourceAsmSplit) ?usize {
        const b = self.breakpoint_requested;
        self.breakpoint_requested = null;
        return b;
    }

    pub fn handleKey(self: *SourceAsmSplit, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('v', .{})) {
            self.show_side_by_side = !self.show_side_by_side;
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
        if (key.is(.enter) or key.matches('b', .{})) {
            self.breakpoint_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SourceAsmSplit, event: MouseEvent, area: Rect) bool {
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
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const row_off: usize = event.row - body.y;
            const step: usize = if (self.show_side_by_side) row_off else row_off / 2;
            const vis_pairs: usize = if (self.show_side_by_side) body.height else @max(@as(usize, 1), body.height / 2);
            const top: usize = if (cur >= vis_pairs) cur - vis_pairs + 1 else 0;
            const next = @min(top + step, n - 1);
            if (next == cur) self.breakpoint_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SourceAsmSplit, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.pairs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pc_st = self.pc_success_style.over(self.style);
        const lin_st = self.line_info_style.over(self.style);
        const asm_st = self.asm_accent_style.over(self.style);
        const brd_st = self.border_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(
                hdr,
                if (self.show_side_by_side) " [split · v:interleave]" else " [interleaved · v:split]",
                6,
                meta,
                buf,
            );
            rows.cut(hdr, self.function_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        if (self.show_side_by_side) {
            const vis: usize = body.height;
            const top: usize = if (sel >= vis) sel - vis + 1 else 0;
            const left_w: u16 = body.width / 2;

            var r: u16 = 0;
            while (r < body.height and top + r < n) : (r += 1) {
                const idx = top + r;
                const pr = self.pairs[idx];
                const is_sel = (idx == sel) and self.focused;
                const y = body.y + r;

                _ = buf.setCell(
                    body.x,
                    y,
                    if (is_sel) "◆" else if (pr.is_pc) "▸" else " ",
                    if (is_sel) self.selected_style.over(self.style) else if (pr.is_pc) pc_st else self.style,
                );
                if (body.width <= 4) continue;

                var lpane: Rect = .init(body.x + 2, y, left_w -| 2, 1);
                var lbuf: [16]u8 = undefined;
                const ltxt = std.fmt.bufPrint(&lbuf, "{d:>3} ", .{pr.src_line}) catch "";
                lpane = rows.left(lpane, ltxt, lin_st, buf);
                rows.cut(
                    lpane,
                    pr.source_text,
                    if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );

                if (left_w < body.width) {
                    _ = buf.setCell(body.x + left_w, y, "│", brd_st);
                }
                if (left_w + 2 < body.width) {
                    var rpane: Rect = .init(body.x + left_w + 2, y, body.width - left_w - 2, 1);
                    rpane = rows.left(rpane, pr.pc_offset, meta, buf);
                    rpane = rows.left(rpane, " ", meta, buf);
                    rows.cut(
                        rpane,
                        pr.asm_text,
                        if (is_sel) self.selected_style.over(self.style) else if (pr.is_pc) pc_st else asm_st,
                        buf,
                    );
                }
            }
        } else {
            const vis_pairs: usize = @max(@as(usize, 1), body.height / 2);
            const top: usize = if (sel >= vis_pairs) sel - vis_pairs + 1 else 0;
            var r: u16 = 0;
            var p_idx: usize = top;
            while (r < body.height and p_idx < n) : (p_idx += 1) {
                const pr = self.pairs[p_idx];
                const is_sel = (p_idx == sel) and self.focused;
                const y = body.y + r;
                _ = buf.setCell(
                    body.x,
                    y,
                    if (is_sel) "◆" else " ",
                    if (is_sel) self.selected_style.over(self.style) else self.style,
                );
                if (body.width > 2) {
                    var sr: Rect = .init(body.x + 2, y, body.width - 2, 1);
                    var lbuf: [16]u8 = undefined;
                    const ltxt = std.fmt.bufPrint(&lbuf, "{d:>3} ", .{pr.src_line}) catch "";
                    sr = rows.left(sr, ltxt, lin_st, buf);
                    rows.cut(
                        sr,
                        pr.source_text,
                        if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                        buf,
                    );
                }
                r += 1;
                if (r >= body.height) break;
                const ay = body.y + r;
                if (body.width > 4) {
                    var ar: Rect = .init(body.x + 4, ay, body.width - 4, 1);
                    ar = rows.left(ar, "└ ", brd_st, buf);
                    ar = rows.left(ar, pr.pc_offset, meta, buf);
                    ar = rows.left(ar, " ", meta, buf);
                    rows.cut(ar, pr.asm_text, if (pr.is_pc) pc_st else asm_st, buf);
                }
                r += 1;
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "source asm split toggles side-by-side and interleaved disassembly views" {
    var sa: SourceAsmSplit = .{
        .function_name = "sauce.clampTemp",
        .pairs = &.{
            .{ .src_line = 41, .source_text = "const lo = @max(t, 58);", .pc_offset = "+0x00", .asm_text = "fmax s0, s0, s1" },
            .{ .src_line = 42, .source_text = "return @min(lo, 65);", .pc_offset = "+0x04", .asm_text = "fmin s0, s0, s2", .is_pc = true },
        },
    };
    try testing.expect(sa.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sa.selected);
    try testing.expect(sa.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expectEqual(@as(?usize, 1), sa.takeBreakpoint());
    try testing.expect(sa.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!sa.show_side_by_side);
    try testing.expect(sa.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sa.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sa.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sa, "");
    try expectRender(testing.allocator, 1, 1, SourceAsmSplit{}, "N");
}
