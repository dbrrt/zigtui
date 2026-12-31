//! `UndoTree`: branching edit-history tree with revision numbers, timestamps,
//! saved-state badges, active head marker, and diff preview for the selected node.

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

pub const UndoNode = struct {
    rev: u32,
    branch_prefix: []const u8 = "●",
    age: []const u8 = "",
    saved: bool = false,
    active: bool = false,
    summary: []const u8 = "",
    diff_line: []const u8 = "",
};

pub const UndoTree = struct {
    title: []const u8 = "Undo Tree",
    nodes: []const UndoNode = &.{},
    selected: usize = 0,
    restore_requested: ?usize = null,
    show_diff: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No undo revisions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tree_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    saved_info_style: Style = Style.default.withFg(.cyan).withBold(),
    diff_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn savedCount(self: UndoTree) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.saved) count += 1;
        }
        return count;
    }

    pub fn takeRestore(self: *UndoTree) ?usize {
        const r = self.restore_requested;
        self.restore_requested = null;
        return r;
    }

    pub fn handleKey(self: *UndoTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_diff = !self.show_diff;
            return true;
        }
        const n = self.nodes.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.restore_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *UndoTree, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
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
            const has_diff = self.show_diff and after_hdr.height > 1;
            const list_h: u16 = if (has_diff) after_hdr.height - 1 else after_hdr.height;
            const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.restore_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: UndoTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const tree_st = self.tree_accent_style.over(self.style);
        const act_st = self.active_success_style.over(self.style);
        const sav_st = self.saved_info_style.over(self.style);
        const dif_st = self.diff_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} revs ({d} saved)",
                .{ n, self.savedCount() },
                sav_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_diff = self.show_diff and after_hdr.height > 1;
        const list_h: u16 = if (has_diff) after_hdr.height - 1 else after_hdr.height;
        const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const nd = self.nodes[idx];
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
            if (nd.age.len > 0) {
                rem = rows.rightFmt(rem, 4, " {s}", .{nd.age}, meta, buf);
            }

            rem = rows.left(rem, nd.branch_prefix, if (nd.active) act_st else tree_st, buf);

            var rbuf: [16]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, " #{d:<2} ", .{nd.rev}) catch " #0 ";
            rem = rows.left(rem, rtxt, if (nd.active) act_st else meta, buf);

            if (nd.active) {
                rem = rows.left(rem, "[HEAD] ", act_st, buf);
            }
            if (nd.saved) {
                rem = rows.left(rem, "[SAVED] ", sav_st, buf);
            }

            rows.cut(
                rem,
                nd.summary,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }

        if (has_diff) {
            const sel_nd = self.nodes[sel];
            var drow: Rect = .init(after_hdr.x, after_hdr.y + list_h, after_hdr.width, 1);
            drow = rows.left(drow, "Δ ", dif_st, buf);
            const preview = if (sel_nd.diff_line.len > 0) sel_nd.diff_line else "(no diff preview)";
            rows.cut(drow, preview, dif_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "undo tree counts saved revisions and emits restore requests" {
    var ut: UndoTree = .{
        .title = "Undo Tree",
        .nodes = &.{
            .{ .rev = 14, .branch_prefix = "●", .age = "12s", .active = true, .summary = "clamp butter temp to 62C", .diff_line = "+ const max_temp_c: f32 = 62.0;" },
            .{ .rev = 13, .branch_prefix = "├─○", .age = "2m", .saved = true, .summary = "save Hollandaise ratio", .diff_line = "+ const yolk_ratio: f32 = 0.28;" },
            .{ .rev = 12, .branch_prefix = "│ └─○", .age = "6m", .summary = "try tarragon reduction", .diff_line = "- const herb = .parsley;" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ut.savedCount());
    try testing.expect(ut.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ut.selected);
    try testing.expect(ut.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ut.takeRestore());
    try testing.expect(ut.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!ut.show_diff);
    try testing.expect(ut.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 2), ut.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    ut.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, ut, "");
    try expectRender(testing.allocator, 1, 1, UndoTree{}, "N");
}
