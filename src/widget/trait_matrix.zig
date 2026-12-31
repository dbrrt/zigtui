//! `TraitMatrix`: types-by-interfaces capability matrix marking implemented,
//! blanket-derived, partial, and missing protocol methods.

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

pub const TraitCellState = enum {
    implemented,
    blanket,
    partial,
    missing,
};

pub const TraitTypeRow = struct {
    type_name: []const u8,
    cells: []const TraitCellState = &.{},
};

pub const TraitCellPos = struct {
    row: usize,
    col: usize,
};

pub const TraitMatrix = struct {
    title: []const u8 = "Trait Matrix",
    traits: []const []const u8 = &.{},
    types: []const TraitTypeRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    stub_requested: ?TraitCellPos = null,
    show_legend: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No types or traits configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    impl_success_style: Style = Style.default.withFg(.green).withBold(),
    blanket_info_style: Style = Style.default.withFg(.cyan),
    partial_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    missing_danger_style: Style = Style.default.withFg(.red).withBold(),
    type_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn missingCount(self: TraitMatrix) usize {
        var count: usize = 0;
        for (self.types) |tr| {
            for (tr.cells) |c| {
                if (c == .missing) count += 1;
            }
        }
        return count;
    }

    pub fn takeStub(self: *TraitMatrix) ?TraitCellPos {
        const s = self.stub_requested;
        self.stub_requested = null;
        return s;
    }

    pub fn stateGlyph(st: TraitCellState) []const u8 {
        return switch (st) {
            .implemented => "✓",
            .blanket => "~",
            .partial => "!",
            .missing => "✕",
        };
    }

    pub fn handleKey(self: *TraitMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('g', .{})) {
            self.show_legend = !self.show_legend;
            return true;
        }
        const nr = self.types.len;
        const nc = self.traits.len;
        if (nr == 0) return false;
        const cur_r: usize = @min(self.selected_row, nr - 1);
        const cur_c: usize = if (nc > 0) @min(self.selected_col, nc - 1) else 0;
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cur_r + 1, nr - 1);
            return true;
        }
        if (nc > 0 and (key.is(.left) or key.matches('h', .{}))) {
            self.selected_col = cur_c -| 1;
            return true;
        }
        if (nc > 0 and (key.is(.right) or key.matches('l', .{}))) {
            self.selected_col = @min(cur_c + 1, nc - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('s', .{})) {
            self.stub_requested = .{ .row = cur_r, .col = cur_c };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TraitMatrix, event: MouseEvent, area: Rect) bool {
        const nr = self.types.len;
        const nc = self.traits.len;
        if (nr == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_r: usize = @min(self.selected_row, nr - 1);
        if (event.action == .scroll_up) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_row = @min(cur_r + 1, nr - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const after_hdr = rows.below(area, @intFromBool(has_hdr));
            const has_cols = nc > 0 and after_hdr.height > 1;
            const body = rows.below(after_hdr, @intFromBool(has_cols));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur_r >= vis) cur_r - vis + 1 else 0;
            const next_r = @min(top + (event.row - body.y), nr - 1);
            self.selected_row = next_r;
            if (nc > 0 and event.col >= body.x +| 16) {
                const col_idx: usize = (event.col - (body.x + 16)) / 9;
                self.selected_col = @min(col_idx, nc - 1);
            }
            return true;
        }
        return false;
    }

    pub fn render(self: TraitMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const nr = self.types.len;
        const nc = self.traits.len;
        if (nr == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_r: usize = @min(self.selected_row, nr - 1);
        const sel_c: usize = if (nc > 0) @min(self.selected_col, nc - 1) else 0;
        const imp_st = self.impl_success_style.over(self.style);
        const blk_st = self.blanket_info_style.over(self.style);
        const prt_st = self.partial_warning_style.over(self.style);
        const mis_st = self.missing_danger_style.over(self.style);
        const typ_st = self.type_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_legend) {
                hdr = rows.rightFmt(hdr, 6, "✓impl ~auto !part ✕miss({d})", .{self.missingCount()}, meta, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const name_col_w: u16 = @min(after_hdr.width, 16);
        const has_cols = nc > 0 and after_hdr.height > 1;
        if (has_cols) {
            const crow = rows.rowRect(after_hdr, 0);
            rows.cut(.init(crow.x, crow.y, name_col_w, 1), "  Type", meta, buf);
            if (crow.width > name_col_w) {
                var rem: Rect = .init(crow.x + name_col_w, crow.y, crow.width - name_col_w, 1);
                for (self.traits, 0..) |tr_name, c_idx| {
                    if (rem.isEmpty()) break;
                    const cell_w: u16 = @min(rem.width, 9);
                    const is_csel = (c_idx == sel_c) and self.focused;
                    rows.cut(
                        .init(rem.x, rem.y, cell_w, 1),
                        tr_name,
                        if (is_csel) self.header_style.over(self.style) else meta,
                        buf,
                    );
                    rem = .init(rem.x + cell_w, rem.y, rem.width - cell_w, 1);
                }
            }
        }

        const body = rows.below(after_hdr, @intFromBool(has_cols));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel_r >= vis) sel_r - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < nr) : (r += 1) {
            const r_idx = top + r;
            const tr_row = self.types[r_idx];
            const is_rsel = (r_idx == sel_r) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_rsel) "◆" else " ",
                if (is_rsel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const nw: u16 = if (name_col_w > 2) name_col_w - 2 else body.width - 2;
            rows.cut(
                .init(body.x + 2, y, nw, 1),
                tr_row.type_name,
                if (is_rsel) self.selected_style.over(self.style) else typ_st,
                buf,
            );

            if (body.width <= name_col_w) continue;
            var rem: Rect = .init(body.x + name_col_w, y, body.width - name_col_w, 1);
            var c_idx: usize = 0;
            while (c_idx < nc and !rem.isEmpty()) : (c_idx += 1) {
                const cell_w: u16 = @min(rem.width, 9);
                const st_val: TraitCellState = if (c_idx < tr_row.cells.len) tr_row.cells[c_idx] else .missing;
                const is_cell_sel = is_rsel and (c_idx == sel_c);
                const c_st = switch (st_val) {
                    .implemented => imp_st,
                    .blanket => blk_st,
                    .partial => prt_st,
                    .missing => mis_st,
                };
                var cbuf: [16]u8 = undefined;
                const ctxt = if (is_cell_sel)
                    std.fmt.bufPrint(&cbuf, "[◆ {s}]", .{stateGlyph(st_val)}) catch "[✓]"
                else
                    std.fmt.bufPrint(&cbuf, "  {s}  ", .{stateGlyph(st_val)}) catch " ✓ ";
                rows.cut(
                    .init(rem.x, y, cell_w, 1),
                    ctxt,
                    if (is_cell_sel) self.selected_style.over(self.style) else c_st,
                    buf,
                );
                rem = .init(rem.x + cell_w, y, rem.width - cell_w, 1);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "trait matrix counts missing methods and requests stub generation" {
    var tm: TraitMatrix = .{
        .traits = &.{ "Render", "Key", "Mouse", "Format" },
        .types = &.{
            .{ .type_name = "SauceCard", .cells = &.{ .implemented, .implemented, .blanket, .implemented } },
            .{ .type_name = "StockGauge", .cells = &.{ .implemented, .partial, .missing, .blanket } },
        },
    };
    try testing.expectEqual(@as(usize, 1), tm.missingCount());
    try testing.expect(tm.handleKey(.{ .code = .down }));
    try testing.expect(tm.handleKey(.{ .code = .right }));
    try testing.expect(tm.handleKey(.{ .code = .enter }));
    const stub = tm.takeStub().?;
    try testing.expectEqual(@as(usize, 1), stub.row);
    try testing.expectEqual(@as(usize, 1), stub.col);
    try testing.expect(tm.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!tm.show_legend);
    try testing.expect(tm.handleMouse(.{ .col = 28, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), tm.selected_row);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    tm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, tm, "");
    try expectRender(testing.allocator, 1, 1, TraitMatrix{}, "N");
}
