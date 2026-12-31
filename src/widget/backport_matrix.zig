//! `BackportMatrix`: maintenance release-branches grid (`v1.2`, `v1.3`, `v1.4`)
//! tracking cherry-pick status per bugfix PR.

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

pub const BackportCellState = enum {
    landed,
    pending,
    conflict,
    not_needed,
};

pub const BackportTarget = struct {
    row: usize,
    col: usize,
};

pub const BackportPrRow = struct {
    pr_number: u32,
    title: []const u8 = "",
    cells: [4]BackportCellState = .{ .pending, .pending, .pending, .not_needed },
};

pub const BackportMatrix = struct {
    title: []const u8 = "Backport Matrix",
    branches: []const []const u8 = &.{ "v1.2", "v1.3", "v1.4" },
    prs: []const BackportPrRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    pick_requested: ?BackportTarget = null,
    show_titles: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No backport candidates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    landed_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    conflict_danger_style: Style = Style.default.withFg(.red).withBold(),
    na_muted_style: Style = Style.default.withDim(),
    pr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cellBadge(st: BackportCellState, active: bool) []const u8 {
        return if (active) switch (st) {
            .landed => " [✓]  ",
            .pending => " [•]  ",
            .conflict => " [✕]  ",
            .not_needed => " [·]  ",
        } else switch (st) {
            .landed => "  ✓   ",
            .pending => "  •   ",
            .conflict => "  ✕   ",
            .not_needed => "  ·   ",
        };
    }

    pub fn takePick(self: *BackportMatrix) ?BackportTarget {
        const p = self.pick_requested;
        self.pick_requested = null;
        return p;
    }

    pub fn handleKey(self: *BackportMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_titles = !self.show_titles;
            return true;
        }
        const n = self.prs.len;
        const cols: usize = @min(self.branches.len, 4);
        if (n == 0 or cols == 0) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        const cur_c: usize = @min(self.selected_col, cols - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_col = cur_c -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_col = @min(cur_c + 1, cols - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('c', .{})) {
            self.pick_requested = .{ .row = cur_r, .col = cur_c };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BackportMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.prs.len;
        const cols: usize = @min(self.branches.len, 4);
        if (n == 0 or cols == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        if (event.action == .scroll_up) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur_r >= vis) cur_r - vis + 1 else 0;
            const next_r = @min(top + (event.row - body.y), n - 1);
            const grid_w: u16 = @intCast(cols * 6);
            if (area.width > grid_w and event.col >= area.x + area.width - grid_w) {
                const rel: usize = event.col - (area.x + area.width - grid_w);
                self.selected_col = @min(rel / 6, cols - 1);
            }
            if (next_r == cur_r) {
                self.pick_requested = .{ .row = next_r, .col = @min(self.selected_col, cols - 1) };
            }
            self.selected_row = next_r;
            return true;
        }
        return false;
    }

    pub fn render(self: BackportMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.prs.len;
        const cols: usize = @min(self.branches.len, 4);
        if (n == 0 or cols == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_r: usize = @min(self.selected_row, n - 1);
        const sel_c: usize = @min(self.selected_col, cols - 1);
        const lnd_st = self.landed_success_style.over(self.style);
        const pnd_st = self.pending_warning_style.over(self.style);
        const cnf_st = self.conflict_danger_style.over(self.style);
        const na_st = self.na_muted_style.over(self.style);
        const pr_st = self.pr_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            var ci: usize = cols;
            while (ci > 0) {
                ci -= 1;
                hdr = rows.rightFmt(hdr, 4, " {s:<5}", .{self.branches[ci]}, self.header_style.over(self.style), buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel_r >= vis) sel_r - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pr = self.prs[idx];
            const is_sel_r = (idx == sel_r) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel_r) "◆" else " ",
                if (is_sel_r) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            var ci: usize = cols;
            while (ci > 0) {
                ci -= 1;
                const st = pr.cells[ci];
                const is_cell = is_sel_r and (ci == sel_c);
                const cell_st = if (is_cell)
                    self.selected_style.over(self.style)
                else switch (st) {
                    .landed => lnd_st,
                    .pending => pnd_st,
                    .conflict => cnf_st,
                    .not_needed => na_st,
                };
                rem = rows.right(rem, cellBadge(st, is_cell), 4, cell_st, buf);
            }

            var pbuf: [16]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "#{d} ", .{pr.pr_number}) catch "";
            rem = rows.left(rem, ptxt, pr_st, buf);

            if (self.show_titles and pr.title.len > 0) {
                rows.cut(
                    rem,
                    pr.title,
                    if (is_sel_r) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "backport matrix navigates 2D branch grid and triggers cherry-pick target" {
    var bm: BackportMatrix = .{
        .branches = &.{ "v1.2", "v1.3", "v1.4" },
        .prs = &.{
            .{ .pr_number = 412, .title = "clamp hollandaise temp", .cells = .{ .landed, .landed, .pending, .not_needed } },
            .{ .pr_number = 419, .title = "fix brine salinity overflow", .cells = .{ .conflict, .pending, .landed, .not_needed } },
        },
    };
    try testing.expect(bm.handleKey(.{ .code = .down }));
    try testing.expect(bm.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), bm.selected_row);
    try testing.expectEqual(@as(usize, 1), bm.selected_col);
    try testing.expect(bm.handleKey(.{ .code = .{ .char = 'c' } }));
    const pick = bm.takePick().?;
    try testing.expectEqual(@as(usize, 1), pick.row);
    try testing.expectEqual(@as(usize, 1), pick.col);
    try testing.expect(bm.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!bm.show_titles);
    try testing.expect(bm.handleMouse(.{ .col = 52, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bm.selected_row);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bm, "");
    try expectRender(testing.allocator, 1, 1, BackportMatrix{}, "N");
}
