//! `StackGraph`: stacked-branches dependency ladder showing parent-child PR
//! chain, needs-restack flags, approval state, and sync order.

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

pub const StackBranchNode = struct {
    branch: []const u8,
    pr_number: u32 = 0,
    needs_restack: bool = false,
    approved: bool = false,
    ahead: u16 = 0,
};

pub const StackGraph = struct {
    title: []const u8 = "Stacked PR Chain",
    trunk: []const u8 = "main",
    stack: []const StackBranchNode = &.{},
    selected: usize = 0,
    restack_requested: ?usize = null,
    show_pr_numbers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No stacked branches",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    restack_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pr_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    branch_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn restackCount(self: StackGraph) usize {
        var count: usize = 0;
        for (self.stack) |nd| {
            if (nd.needs_restack) count += 1;
        }
        return count;
    }

    pub fn takeRestack(self: *StackGraph) ?usize {
        const r = self.restack_requested;
        self.restack_requested = null;
        return r;
    }

    pub fn handleKey(self: *StackGraph, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_pr_numbers = !self.show_pr_numbers;
            return true;
        }
        const n = self.stack.len;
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
            self.restack_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StackGraph, event: MouseEvent, area: Rect) bool {
        const n = self.stack.len;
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
            if (next == cur) self.restack_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: StackGraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.stack.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const rst_st = self.restack_warning_style.over(self.style);
        const pr_st = self.pr_accent_style.over(self.style);
        const br_st = self.branch_info_style.over(self.style);

        const r_cnt = self.restackCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "base:{s} ({d} restack)",
                .{ self.trunk, r_cnt },
                if (r_cnt > 0) rst_st else ok_st,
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
            const nd = self.stack[idx];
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
            if (nd.needs_restack) {
                rem = rows.right(rem, " [!RESTACK]", 4, rst_st, buf);
            } else if (nd.approved) {
                rem = rows.right(rem, " [✓ APPRV]", 4, ok_st, buf);
            } else {
                rem = rows.rightFmt(rem, 4, " +{d}c", .{nd.ahead}, meta, buf);
            }

            const rung = if (idx + 1 == n) "└● " else "├● ";
            rem = rows.left(rem, rung, if (nd.needs_restack) rst_st else ok_st, buf);

            if (self.show_pr_numbers and nd.pr_number > 0) {
                var pbuf: [16]u8 = undefined;
                const ptxt = std.fmt.bufPrint(&pbuf, "#{d} ", .{nd.pr_number}) catch "";
                rem = rows.left(rem, ptxt, pr_st, buf);
            }

            rows.cut(
                rem,
                nd.branch,
                if (is_sel) self.selected_style.over(self.style) else br_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stack graph identifies branches needing restack and triggers restack order" {
    var sg: StackGraph = .{
        .stack = &.{
            .{ .branch = "feat/sauce-types", .pr_number = 412, .approved = true, .ahead = 2 },
            .{ .branch = "feat/brix-sensor", .pr_number = 413, .needs_restack = true, .ahead = 4 },
            .{ .branch = "feat/plating-ui", .pr_number = 414, .ahead = 1 },
        },
    };
    try testing.expectEqual(@as(usize, 1), sg.restackCount());
    try testing.expect(sg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sg.selected);
    try testing.expect(sg.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), sg.takeRestack());
    try testing.expect(sg.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!sg.show_pr_numbers);
    try testing.expect(sg.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), sg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sg, "");
    try expectRender(testing.allocator, 1, 1, StackGraph{}, "N");
}
