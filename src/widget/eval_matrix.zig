//! `EvalMatrix`: a prompt-by-model evaluation grid with pass rates, scores
//! and an inline preview of the selected cell's output.

const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const EvalCell = struct {
    passed: bool = true,
    /// Optional 0–100 score percentage.
    score: ?u8 = null,
    latency_ms: ?u64 = null,
    output: []const u8 = "",
};

pub const EvalCase = struct {
    name: []const u8,
    /// One entry per column in `EvalMatrix.models`.
    results: []const EvalCell = &.{},
};

pub const EvalMatrix = struct {
    models: []const []const u8 = &.{},
    cases: []const EvalCase = &.{},
    row: usize = 0,
    col: usize = 0,
    offset: usize = 0,
    show_preview: bool = true,
    focused: bool = false,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_style: Style = Style.default.withFg(.green),
    fail_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Number of passing cases for model column `model_index`.
    pub fn passCount(self: EvalMatrix, model_index: usize) usize {
        var count: usize = 0;
        for (self.cases) |c| {
            if (model_index < c.results.len and c.results[model_index].passed) count += 1;
        }
        return count;
    }

    fn curRow(self: *const EvalMatrix) usize {
        return @min(self.row, self.cases.len -| 1);
    }

    fn curCol(self: *const EvalMatrix) usize {
        return @min(self.col, self.models.len -| 1);
    }

    fn bodyRows(self: *const EvalMatrix, total_height: u16) u16 {
        if (total_height <= 1) return 0;
        const reserve_preview: u16 = @intFromBool(self.show_preview and total_height >= 3);
        return total_height - 1 - reserve_preview;
    }

    fn labelWidth(self: *const EvalMatrix, total_width: u16) u16 {
        if (self.models.len == 0) return total_width;
        var longest: u16 = 6;
        for (self.cases) |c| longest = @max(longest, text.width(c.name));
        return @min(longest +| 1, total_width * 2 / 5);
    }

    fn view(self: *const EvalMatrix, total_height: u16) Viewport {
        const h = self.bodyRows(total_height);
        return .{ .total = self.cases.len, .height = h, .offset = @min(self.offset, self.cases.len -| h) };
    }

    /// Arrow keys navigate across cases and model columns; Home/End/Page keys
    /// jump vertically.
    pub fn handleKey(self: *EvalMatrix, key: Key, area: Rect) bool {
        if (!self.focused or self.cases.len == 0) return false;
        if (self.models.len > 0) {
            if (key.is(.left) or key.matches('h', .{})) {
                self.col = self.curCol() -| 1;
                return true;
            }
            if (key.is(.right) or key.matches('l', .{})) {
                self.col = @min(self.curCol() + 1, self.models.len - 1);
                return true;
            }
        }
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v = self.view(area.height);
        self.row = v.moved(self.curRow(), move);
        if (v.height > 0) self.offset = v.reveal(self.row);
        return true;
    }

    /// Clicking a cell selects its case and model; the wheel scrolls cases.
    pub fn handleMouse(self: *EvalMatrix, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or self.cases.len == 0) return false;
        const v = self.view(area.height);
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press) or v.height == 0) return false;
        const body: Rect = .init(area.x, area.y + 1, area.width, v.height);
        const clicked_row = v.rowAt(body, event.position()) orelse return false;
        self.row = clicked_row;

        const lw = self.labelWidth(area.width);
        if (self.models.len > 0 and event.col >= area.x + lw and area.width > lw) {
            // The column whose edges, as `render` rounds them, hold the pointer.
            const at: usize = event.col - (area.x + lw);
            const cols_w: usize = area.width - lw;
            self.col = ((at + 1) * self.models.len - 1) / cols_w;
        }
        return true;
    }

    pub fn render(self: EvalMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const lw = self.labelWidth(area.width);
        const sel_r = self.curRow();
        const sel_c = self.curCol();

        // Header row.
        const head: Rect = .init(area.x, area.y, area.width, 1);
        if (lw > 0) (Content{ .text = "Case" }).draw(.init(head.x, head.y, lw, 1), buf, self.header_style.over(self.style), .left, "…");
        if (self.models.len > 0 and area.width > lw) {
            const cols_w = area.width - lw;
            const n_cols: u16 = @intCast(self.models.len);
            for (self.models, 0..) |model, c_idx| {
                const start = head.x + lw + @as(u16, @intCast(@as(u32, cols_w) * @as(u32, @intCast(c_idx)) / n_cols));
                const end = head.x + lw + @as(u16, @intCast(@as(u32, cols_w) * @as(u32, @intCast(c_idx + 1)) / n_cols));
                if (end <= start) continue;
                var h_buf: [64]u8 = undefined;
                const label = if (self.cases.len > 0)
                    std.fmt.bufPrint(&h_buf, "{s} {d}/{d}", .{ model, self.passCount(c_idx), self.cases.len }) catch model
                else
                    model;
                (Content{ .text = label }).draw(.init(start, head.y, end - start, 1), buf, self.header_style.over(self.style), .left, "…");
            }
        }

        const v = self.view(area.height);
        const offset = v.offset;
        for (0..v.height) |k| {
            const r_idx = offset + k;
            if (r_idx >= self.cases.len) break;
            const y = area.y + 1 + @as(u16, @intCast(k));
            const case = self.cases[r_idx];
            const row_st = if (r_idx == sel_r and self.models.len == 0 and self.focused)
                self.selected_style.over(self.style)
            else if (r_idx == sel_r)
                self.header_style.over(self.style)
            else
                self.style;
            if (lw > 0) (Content{ .text = case.name }).draw(.init(area.x, y, lw -| 1, 1), buf, row_st, .left, "…");

            if (self.models.len > 0 and area.width > lw) {
                const cols_w = area.width - lw;
                const n_cols: u16 = @intCast(self.models.len);
                for (0..self.models.len) |c_idx| {
                    const start = area.x + lw + @as(u16, @intCast(@as(u32, cols_w) * @as(u32, @intCast(c_idx)) / n_cols));
                    const end = area.x + lw + @as(u16, @intCast(@as(u32, cols_w) * @as(u32, @intCast(c_idx + 1)) / n_cols));
                    if (end <= start) continue;
                    const cell_rect: Rect = .init(start, y, end - start, 1);
                    const is_sel = r_idx == sel_r and c_idx == sel_c;
                    if (c_idx < case.results.len) {
                        self.renderCell(case.results[c_idx], is_sel, cell_rect, buf);
                    } else {
                        const base = if (is_sel and self.focused) self.selected_style.over(self.style) else self.meta_style.over(self.style);
                        buf.fill(cell_rect, " ", base);
                        _ = buf.setString(cell_rect.x, cell_rect.y, "—", cell_rect.width, base);
                    }
                }
            }
        }

        if (self.show_preview and area.height >= 3 and self.cases.len > 0) {
            const preview_row: Rect = .init(area.x, area.bottom() - 1, area.width, 1);
            const case = self.cases[sel_r];
            const out = if (sel_c < case.results.len) case.results[sel_c].output else "";
            const model = if (sel_c < self.models.len) self.models[sel_c] else "";
            var p_buf: [192]u8 = undefined;
            const summary = if (out.len > 0 and model.len > 0)
                std.fmt.bufPrint(&p_buf, "▸ {s} · {s}: {s}", .{ case.name, model, out }) catch out
            else if (out.len > 0)
                std.fmt.bufPrint(&p_buf, "▸ {s}: {s}", .{ case.name, out }) catch out
            else
                std.fmt.bufPrint(&p_buf, "▸ {s}", .{case.name}) catch case.name;
            const single_line = summary[0 .. std.mem.indexOfScalar(u8, summary, '\n') orelse summary.len];
            (Content{ .text = single_line }).draw(preview_row, buf, self.meta_style.over(self.style), .left, "…");
        }
    }

    fn renderCell(self: *const EvalMatrix, cell: EvalCell, is_selected: bool, rect: Rect, buf: *Buffer) void {
        const base = if (is_selected and self.focused) self.selected_style.over(self.style) else self.style;
        buf.fill(rect, " ", base);
        const mark = if (cell.passed) "✓" else "✗";
        const mark_st = if (cell.passed) self.pass_style.over(base) else self.fail_style.over(base);
        const x = buf.setString(rect.x, rect.y, mark, rect.width, mark_st);

        var detail_buf: [32]u8 = undefined;
        var dur_buf: [32]u8 = undefined;
        const detail = if (cell.score) |sc|
            std.fmt.bufPrint(&detail_buf, " {d}%", .{@min(sc, 100)}) catch ""
        else if (cell.latency_ms) |ms|
            std.fmt.bufPrint(&detail_buf, " {s}", .{format.duration(ms, &dur_buf)}) catch ""
        else
            "";
        if (detail.len > 0 and x < rect.right()) {
            const st = if (is_selected and !self.focused) self.header_style.over(base) else self.meta_style.over(base);
            _ = buf.setString(x, rect.y, detail, rect.right() - x, st);
        }
    }
};

const testing = std.testing;

test "eval matrix navigates cells and counts passes" {
    var matrix: EvalMatrix = .{
        .focused = true,
        .models = &.{ "sonnet", "haiku" },
        .cases = &.{
            .{ .name = "late_order", .results = &.{ .{ .passed = true, .score = 98, .output = "table 9" }, .{ .passed = false, .score = 40, .output = "none" } } },
            .{ .name = "sql_join", .results = &.{ .{ .passed = true, .score = 92, .output = "SELECT *" }, .{ .passed = true, .score = 88, .output = "SELECT id" } } },
        },
    };
    try testing.expectEqual(2, matrix.passCount(0));
    try testing.expectEqual(1, matrix.passCount(1));

    const area: Rect = .init(0, 0, 44, 5);
    try testing.expect(matrix.handleKey(.{ .code = .right }, area));
    try testing.expectEqual(1, matrix.col);
    try testing.expect(matrix.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(1, matrix.row);
}

test "eval matrix renders safely at small sizes" {
    const matrix: EvalMatrix = .{
        .focused = true,
        .models = &.{ "sonnet", "haiku" },
        .cases = &.{
            .{ .name = "late_order", .results = &.{ .{ .passed = true, .score = 98, .output = "ok" }, .{ .passed = false, .score = 40 } } },
        },
    };
    for ([_]u16{ 0, 1, 4, 15, 46 }) |w| {
        for ([_]u16{ 0, 1, 2, 3, 6 }) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, w, h));
            defer buf.deinit();
            matrix.render(buf.area, &buf);
        }
    }
}

test "a click selects the cell that is drawn there" {
    var matrix: EvalMatrix = .{ .models = &.{ "a", "b", "c" }, .cases = &.{.{ .name = "one" }}, .show_preview = false };
    const area: Rect = .init(0, 0, 15, 2);
    try testing.expectEqual(6, matrix.labelWidth(area.width));
    for ([_]usize{ 0, 0, 0, 1, 1, 1, 2, 2, 2 }, 6..) |want, x| {
        try testing.expect(matrix.handleMouse(.{ .col = @intCast(x), .row = 1, .button = .left, .action = .press }, area));
        try testing.expectEqual(want, matrix.col);
    }
    matrix.models = &.{ "a", "b" };
    for ([_]usize{ 0, 0, 0, 0, 1, 1, 1, 1, 1 }, 6..) |want, x| {
        _ = matrix.handleMouse(.{ .col = @intCast(x), .row = 1, .button = .left, .action = .press }, area);
        try testing.expectEqual(want, matrix.col);
    }
}
