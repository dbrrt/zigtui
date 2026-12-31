//! `IrPassDiff`: compiler optimization pipeline viewer diffing IR before and
//! after each selected lowering or optimization pass.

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

pub const IrDiffOp = enum {
    unchanged,
    removed,
    added,
};

pub const IrDiffLine = struct {
    op: IrDiffOp = .unchanged,
    inst: []const u8,
};

pub const IrOptPass = struct {
    name: []const u8,
    delta_insts: i16 = 0,
    lines: []const IrDiffLine = &.{},
};

pub const IrPassDiff = struct {
    function_name: []const u8 = "@kernel",
    passes: []const IrOptPass = &.{},
    selected_pass: usize = 0,
    selected_line: usize = 0,
    inspect_requested: ?usize = null,
    show_unchanged: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No IR optimization passes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    removed_danger_style: Style = Style.default.withFg(.red),
    pass_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    inst_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInspect(self: *IrPassDiff) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn visibleLineCount(self: IrPassDiff, pass_idx: usize) usize {
        if (pass_idx >= self.passes.len) return 0;
        if (self.show_unchanged) return self.passes[pass_idx].lines.len;
        var count: usize = 0;
        for (self.passes[pass_idx].lines) |ln| {
            if (ln.op != .unchanged) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *IrPassDiff, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('u', .{})) {
            self.show_unchanged = !self.show_unchanged;
            self.selected_line = 0;
            return true;
        }
        const np = self.passes.len;
        if (np == 0) return false;
        const cur_p: usize = @min(self.selected_pass, np - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_pass = cur_p -| 1;
            self.selected_line = 0;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_pass = @min(cur_p + 1, np - 1);
            self.selected_line = 0;
            return true;
        }
        const nl = self.visibleLineCount(cur_p);
        if (nl == 0) return false;
        const cur_l: usize = @min(self.selected_line, nl - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_line = cur_l -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_line = @min(cur_l + 1, nl - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur_p;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IrPassDiff, event: MouseEvent, area: Rect) bool {
        const np = self.passes.len;
        if (np == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_p: usize = @min(self.selected_pass, np - 1);
        const nl = self.visibleLineCount(cur_p);
        const cur_l: usize = if (nl > 0) @min(self.selected_line, nl - 1) else 0;
        if (event.action == .scroll_up and nl > 0) {
            self.selected_line = cur_l -| 1;
            return true;
        }
        if (event.action == .scroll_down and nl > 0) {
            self.selected_line = @min(cur_l + 1, nl - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const hdr_rows: u16 = @intFromBool(has_hdr);
            const has_bar = area.height > hdr_rows + 1;
            if (has_bar and event.row == area.y + hdr_rows and area.width > 0) {
                const rel: usize = event.col - area.x;
                self.selected_pass = @min((rel * np) / area.width, np - 1);
                self.selected_line = 0;
                return true;
            }
            const top_rows: u16 = hdr_rows + @as(u16, @intFromBool(has_bar));
            const body = rows.below(area, top_rows);
            if (nl == 0 or body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur_l >= vis) cur_l - vis + 1 else 0;
            const next_l = @min(top + (event.row - body.y), nl - 1);
            if (next_l == cur_l) self.inspect_requested = cur_p;
            self.selected_line = next_l;
            return true;
        }
        return false;
    }

    pub fn render(self: IrPassDiff, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const np = self.passes.len;
        if (np == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_p: usize = @min(self.selected_pass, np - 1);
        const pass = self.passes[sel_p];
        const add_st = self.added_success_style.over(self.style);
        const rem_st = self.removed_danger_style.over(self.style);
        const pas_st = self.pass_accent_style.over(self.style);
        const ins_st = self.inst_info_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, cur_y);
            const sign: []const u8 = if (pass.delta_insts > 0) "+" else "";
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}{d} insts (pass {d}/{d})",
                .{ sign, pass.delta_insts, sel_p + 1, np },
                if (pass.delta_insts <= 0) add_st else rem_st,
                buf,
            );
            rows.cut(hdr, self.function_name, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (cur_y + 1 < area.height) {
            var bar = rows.rowRect(area, cur_y);
            for (self.passes, 0..) |p, pi| {
                if (pi > 0) bar = rows.left(bar, " ▸ ", meta, buf);
                var pbuf: [32]u8 = undefined;
                const ptxt = if (pi == sel_p)
                    std.fmt.bufPrint(&pbuf, "[*{s}]", .{p.name}) catch p.name
                else
                    std.fmt.bufPrint(&pbuf, " {s} ", .{p.name}) catch p.name;
                bar = rows.left(
                    bar,
                    ptxt,
                    if (pi == sel_p) pas_st else meta,
                    buf,
                );
            }
            cur_y += 1;
        }

        const body = rows.below(area, cur_y);
        const nl = self.visibleLineCount(sel_p);
        if (body.isEmpty() or nl == 0) return;

        const sel_l: usize = @min(self.selected_line, nl - 1);
        const vis: usize = body.height;
        const top: usize = if (sel_l >= vis) sel_l - vis + 1 else 0;

        var v_idx: usize = 0;
        var r: u16 = 0;
        for (pass.lines) |ln| {
            if (!self.show_unchanged and ln.op == .unchanged) continue;
            if (v_idx >= top and r < body.height) {
                const is_sel = (v_idx == sel_l) and self.focused;
                const y = body.y + r;
                _ = buf.setCell(
                    body.x,
                    y,
                    if (is_sel) "◆" else " ",
                    if (is_sel) self.selected_style.over(self.style) else self.style,
                );
                if (body.width > 2) {
                    var lr: Rect = .init(body.x + 2, y, body.width - 2, 1);
                    const prefix: []const u8 = switch (ln.op) {
                        .unchanged => "  ",
                        .removed => "- ",
                        .added => "+ ",
                    };
                    const l_st = switch (ln.op) {
                        .unchanged => ins_st,
                        .removed => rem_st,
                        .added => add_st,
                    };
                    lr = rows.left(lr, prefix, l_st, buf);
                    rows.cut(
                        lr,
                        ln.inst,
                        if (is_sel) self.selected_style.over(self.style) else l_st,
                        buf,
                    );
                }
                r += 1;
            }
            v_idx += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ir pass diff switches optimization passes and filters unchanged instructions" {
    var ip: IrPassDiff = .{
        .function_name = "@whiskKernel",
        .passes = &.{
            .{
                .name = "InstCombine",
                .delta_insts = -1,
                .lines = &.{
                    .{ .op = .unchanged, .inst = "%0 = load f32, ptr %t" },
                    .{ .op = .removed, .inst = "%1 = fmul f32 %0, 2.0" },
                    .{ .op = .added, .inst = "%1 = fadd f32 %0, %0" },
                },
            },
            .{
                .name = "Vectorize",
                .delta_insts = -3,
                .lines = &.{
                    .{ .op = .added, .inst = "%v = fadd <4 x f32> %a, %a" },
                },
            },
        },
    };
    try testing.expectEqual(@as(usize, 3), ip.visibleLineCount(0));
    try testing.expect(ip.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ip.selected_line);
    try testing.expect(ip.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), ip.selected_pass);
    try testing.expect(ip.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), ip.takeInspect());
    try testing.expect(ip.handleKey(.{ .code = .left }));
    try testing.expect(ip.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!ip.show_unchanged);
    try testing.expectEqual(@as(usize, 2), ip.visibleLineCount(0));
    try testing.expect(ip.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), ip.selected_line);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    ip.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, ip, "");
    try expectRender(testing.allocator, 1, 1, IrPassDiff{}, "N");
}
