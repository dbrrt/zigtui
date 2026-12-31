//! `ComptimeTrace`: compile-time evaluation call tree showing memoized generic
//! instantiations, branch-quota step count, and evaluated value result.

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

pub const ComptimeEvalNode = struct {
    expr: []const u8,
    result: []const u8 = "",
    quota_steps: u32 = 0,
    depth: u8 = 0,
    memoized: bool = false,
};

pub const ComptimeTrace = struct {
    title: []const u8 = "Comptime Trace",
    branch_quota: u32 = 1000,
    nodes: []const ComptimeEvalNode = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_quotas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No comptime evaluations",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    memo_success_style: Style = Style.default.withFg(.green).withBold(),
    heavy_warning_style: Style = Style.default.withFg(.yellow),
    val_info_style: Style = Style.default.withFg(.cyan),
    tree_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalQuotaUsed(self: ComptimeTrace) u64 {
        var sum: u64 = 0;
        for (self.nodes) |nd| {
            if (!nd.memoized) sum +|= nd.quota_steps;
        }
        return sum;
    }

    pub fn takeInspect(self: *ComptimeTrace) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *ComptimeTrace, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('q', .{})) {
            self.show_quotas = !self.show_quotas;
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
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ComptimeTrace, event: MouseEvent, area: Rect) bool {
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
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ComptimeTrace, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const mem_st = self.memo_success_style.over(self.style);
        const hvy_st = self.heavy_warning_style.over(self.style);
        const val_st = self.val_info_style.over(self.style);
        const tre_st = self.tree_accent_style.over(self.style);
        const used = self.totalQuotaUsed();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "quota {d}/{d}",
                .{ used, self.branch_quota },
                if (used * 2 >= self.branch_quota) hvy_st else mem_st,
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
            if (self.show_quotas) {
                rem = rows.rightFmt(
                    rem,
                    4,
                    " {d}q",
                    .{nd.quota_steps},
                    if (nd.quota_steps >= 200) hvy_st else meta,
                    buf,
                );
            }
            if (nd.memoized) {
                rem = rows.right(rem, " [MEMO]", 4, mem_st, buf);
            }

            const indent: u16 = @min(@as(u16, @min(nd.depth, 3)) * 2, rem.width);
            if (indent > 0) {
                rem = .init(rem.x + indent, y, rem.width - indent, 1);
            }
            rem = rows.left(rem, if (nd.depth == 0) "▸ " else "└ ", tre_st, buf);
            rem = rows.left(
                rem,
                nd.expr,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            if (nd.result.len > 0) {
                var rbuf: [32]u8 = undefined;
                const rtxt = std.fmt.bufPrint(&rbuf, " = {s}", .{nd.result}) catch "";
                rows.cut(rem, rtxt, val_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "comptime trace sums non-memoized quota steps and toggles quota display" {
    var ct: ComptimeTrace = .{
        .branch_quota = 1000,
        .nodes = &.{
            .{ .expr = "SauceMatrix(f32, 4)", .result = "type", .quota_steps = 180, .depth = 0 },
            .{ .expr = "SauceMatrix(f32, 4)", .result = "type", .quota_steps = 180, .depth = 1, .memoized = true },
        },
    };
    try testing.expectEqual(@as(u64, 180), ct.totalQuotaUsed());
    try testing.expect(ct.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ct.selected);
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), ct.takeInspect());
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'q' } }));
    try testing.expect(!ct.show_quotas);
    try testing.expect(ct.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ct.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ct.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ct, "");
    try expectRender(testing.allocator, 1, 1, ComptimeTrace{}, "N");
}
