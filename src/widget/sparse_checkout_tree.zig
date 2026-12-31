//! `SparseCheckoutTree`: repository directory tree with cone-mode inclusion
//! toggles and on-disk working-tree size estimate.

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

pub const SparseDirNode = struct {
    path: []const u8,
    depth: u8 = 0,
    included: bool = true,
    size_mb: u32 = 0,
};

pub const SparseCheckoutTree = struct {
    title: []const u8 = "Sparse Checkout",
    cone_mode: bool = true,
    dirs: []const SparseDirNode = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_sizes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No repository directories",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    inc_success_style: Style = Style.default.withFg(.green).withBold(),
    exc_muted_style: Style = Style.default.withDim(),
    cone_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn includedSizeMb(self: SparseCheckoutTree) u64 {
        var sum: u64 = 0;
        for (self.dirs) |d| {
            if (d.included) sum +|= d.size_mb;
        }
        return sum;
    }

    pub fn includedCount(self: SparseCheckoutTree) usize {
        var count: usize = 0;
        for (self.dirs) |d| {
            if (d.included) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *SparseCheckoutTree) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn handleKey(self: *SparseCheckoutTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_sizes = !self.show_sizes;
            return true;
        }
        const n = self.dirs.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SparseCheckoutTree, event: MouseEvent, area: Rect) bool {
        const n = self.dirs.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SparseCheckoutTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.dirs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const inc_st = self.inc_success_style.over(self.style);
        const exc_st = self.exc_muted_style.over(self.style);
        const con_st = self.cone_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s}] {d}/{d} ({d}MB)",
                .{
                    if (self.cone_mode) "cone" else "pattern",
                    self.includedCount(),
                    n,
                    self.includedSizeMb(),
                },
                con_st,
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
            const d = self.dirs[idx];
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
            if (self.show_sizes) {
                rem = rows.rightFmt(
                    rem,
                    4,
                    " {d}MB",
                    .{d.size_mb},
                    if (d.included) con_st else exc_st,
                    buf,
                );
            }

            const dep: u16 = @min(@as(u16, d.depth), 5);
            var step: u16 = 0;
            while (step < dep and rem.width > 2) : (step += 1) {
                rem = rows.left(rem, "  ", meta, buf);
            }

            rem = rows.left(
                rem,
                if (d.included) "[✓] " else "[ ] ",
                if (d.included) inc_st else exc_st,
                buf,
            );

            rows.cut(
                rem,
                d.path,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (d.included)
                    self.label_style.over(self.style)
                else
                    exc_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sparse checkout tree estimates working tree megabytes and toggles cone paths" {
    var sc: SparseCheckoutTree = .{
        .dirs = &.{
            .{ .path = "pkgs/pantry-core/", .depth = 0, .included = true, .size_mb = 18 },
            .{ .path = "apps/bistro-tui/", .depth = 0, .included = true, .size_mb = 12 },
            .{ .path = "datasets/wine-archive/", .depth = 0, .included = false, .size_mb = 640 },
        },
    };
    try testing.expectEqual(@as(u64, 30), sc.includedSizeMb());
    try testing.expectEqual(@as(usize, 2), sc.includedCount());
    try testing.expect(sc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sc.selected);
    try testing.expect(sc.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expectEqual(@as(?usize, 1), sc.takeToggle());
    try testing.expect(sc.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!sc.show_sizes);
    try testing.expect(sc.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), sc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sc, "");
    try expectRender(testing.allocator, 1, 1, SparseCheckoutTree{}, "N");
}
