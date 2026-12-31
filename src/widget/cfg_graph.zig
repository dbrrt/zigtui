//! `CfgGraph`: basic-block control-flow graph drawing entry, branch true/false
//! edges, loop back-edges, and dominators.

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

pub const CfgBlockNode = struct {
    label: []const u8,
    dom_parent: []const u8 = "",
    true_target: []const u8 = "",
    false_target: []const u8 = "",
    is_loop_header: bool = false,
    inst_count: u16 = 0,
};

pub const CfgGraph = struct {
    function_name: []const u8 = "CFG: main",
    blocks: []const CfgBlockNode = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_dominators: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No basic blocks in CFG",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    true_success_style: Style = Style.default.withFg(.green).withBold(),
    false_danger_style: Style = Style.default.withFg(.red),
    loop_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    dom_info_style: Style = Style.default.withFg(.cyan),
    edge_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn loopCount(self: CfgGraph) usize {
        var count: usize = 0;
        for (self.blocks) |b| {
            if (b.is_loop_header) count += 1;
        }
        return count;
    }

    pub fn takeJump(self: *CfgGraph) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn handleKey(self: *CfgGraph, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_dominators = !self.show_dominators;
            return true;
        }
        const n = self.blocks.len;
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
        if (key.is(.enter) or key.matches('g', .{})) {
            self.jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CfgGraph, event: MouseEvent, area: Rect) bool {
        const n = self.blocks.len;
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

    pub fn render(self: CfgGraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.blocks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const tru_st = self.true_success_style.over(self.style);
        const fls_st = self.false_danger_style.over(self.style);
        const lop_st = self.loop_warning_style.over(self.style);
        const dom_st = self.dom_info_style.over(self.style);
        const edg_st = self.edge_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} blocks · {d} loops",
                .{ n, self.loopCount() },
                dom_st,
                buf,
            );
            rows.cut(hdr, self.function_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const blk = self.blocks[idx];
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
            rem = rows.rightFmt(rem, 4, " {d}i", .{blk.inst_count}, meta, buf);
            if (self.show_dominators and blk.dom_parent.len > 0) {
                rem = rows.rightFmt(rem, 4, " dom:{s}", .{blk.dom_parent}, dom_st, buf);
            }

            const rail: []const u8 = if (idx == 0) "● " else if (blk.is_loop_header) "┼ " else "├ ";
            rem = rows.left(rem, rail, if (blk.is_loop_header) lop_st else edg_st, buf);

            var lbuf: [20]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "{s:<8} ", .{blk.label}) catch blk.label;
            rem = rows.left(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (blk.is_loop_header) {
                rem = rows.left(rem, "[LOOP] ", lop_st, buf);
            }
            if (blk.true_target.len > 0) {
                var tbuf: [24]u8 = undefined;
                const ttxt = std.fmt.bufPrint(&tbuf, "T▸{s} ", .{blk.true_target}) catch "";
                rem = rows.left(rem, ttxt, tru_st, buf);
            }
            if (blk.false_target.len > 0) {
                var fbuf: [24]u8 = undefined;
                const ftxt = std.fmt.bufPrint(&fbuf, "F▸{s}", .{blk.false_target}) catch "";
                rows.cut(rem, ftxt, fls_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cfg graph counts loop headers and navigates basic block edges" {
    var cg: CfgGraph = .{
        .function_name = "CFG: whiskLoop",
        .blocks = &.{
            .{ .label = "%entry", .true_target = "%loop", .inst_count = 4 },
            .{ .label = "%loop", .dom_parent = "%entry", .true_target = "%body", .false_target = "%exit", .is_loop_header = true, .inst_count = 6 },
        },
    };
    try testing.expectEqual(@as(usize, 1), cg.loopCount());
    try testing.expect(cg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cg.selected);
    try testing.expect(cg.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expectEqual(@as(?usize, 1), cg.takeJump());
    try testing.expect(cg.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!cg.show_dominators);
    try testing.expect(cg.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cg, "");
    try expectRender(testing.allocator, 1, 1, CfgGraph{}, "N");
}
