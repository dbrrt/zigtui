//! `ComparisonTable`: side-by-side option matrix with sticky attribute labels,
//! highlighted recommendation marker, and row/column keyboard navigation.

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

pub const ComparisonOption = struct {
    name: []const u8,
    recommended: bool = false,
};

pub const ComparisonFeature = struct {
    label: []const u8,
    values: []const []const u8 = &.{},
};

pub const ComparisonTable = struct {
    options: []const ComparisonOption = &.{},
    features: []const ComparisonFeature = &.{},
    selected: usize = 0,
    selected_col: usize = 0,
    offset: usize = 0,
    picked_col: ?usize = null,
    show_recommended: bool = true,
    empty_text: []const u8 = "No options to compare",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    recommended_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    yes_success_style: Style = Style.default.withFg(.green).withBold(),
    no_meta_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Column index chosen with Enter, once.
    pub fn takePickedCol(self: *ComparisonTable) ?usize {
        return rows.take(&self.picked_col);
    }

    fn bodyArea(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    /// Up/Down selects a feature row; Left/Right selects an option column; Enter picks it.
    pub fn handleKey(self: *ComparisonTable, key: Key, area: Rect) bool {
        if (!self.focused or (self.options.len == 0 and self.features.len == 0)) return false;
        if (self.options.len > 0) {
            const col = @min(self.selected_col, self.options.len - 1);
            if (key.is(.left) or key.matches('h', .{})) {
                self.selected_col = col -| 1;
                return true;
            }
            if (key.is(.right) or key.matches('l', .{})) {
                self.selected_col = @min(col + 1, self.options.len - 1);
                return true;
            }
            if (key.is(.enter)) {
                self.picked_col = col;
                return true;
            }
        }
        return rows.handleKey(self, key, self.features.len, bodyArea(area).height);
    }

    pub fn handleMouse(self: *ComparisonTable, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press) and self.options.len > 0) {
            const label_w = self.labelWidth(area.width);
            if (event.col > area.x +| label_w) {
                const rem = area.width -| (label_w +| 1);
                const col_w = @max(@as(u16, 1), rem / @as(u16, @intCast(@min(self.options.len, 64))));
                const c = (event.col - (area.x + label_w + 1)) / @max(@as(u16, 1), col_w +| 1);
                self.selected_col = @min(@as(usize, c), self.options.len - 1);
                if (area.height > 1 and event.row == area.y) return true;
            }
        }
        return rows.handleMouse(self, event, bodyArea(area), self.features.len) != .none;
    }

    fn labelWidth(self: ComparisonTable, total_w: u16) u16 {
        const max_label = @min(@as(u16, 18), total_w / 3);
        return @max(@as(u16, 6), rows.widest(self.features, "label", max_label));
    }

    pub fn render(self: ComparisonTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.options.len == 0 and self.features.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const n_cols = @min(self.options.len, 32);
        const cur_col = if (n_cols > 0) @min(self.selected_col, n_cols - 1) else 0;
        const label_w = @min(self.labelWidth(area.width), area.width);
        const cols_avail = area.width -| (label_w +| 1);
        const col_w: u16 = if (n_cols == 0 or cols_avail == 0)
            0
        else
            @max(@as(u16, 3), (cols_avail -| @as(u16, @intCast(n_cols - 1))) / @as(u16, @intCast(n_cols)));

        if (area.height > 1 or self.features.len == 0) {
            var hdr = rows.column(rows.rowRect(area, 0), "feature", label_w, meta, buf);
            for (self.options[0..n_cols], 0..) |opt, ci| {
                if (hdr.isEmpty() or col_w == 0) break;
                const cell = rows.first(hdr, col_w);
                const is_sel_col = self.focused and ci == cur_col;
                const h_st = if (is_sel_col)
                    self.selected_style.over(self.style)
                else if (opt.recommended and self.show_recommended)
                    self.recommended_accent_style.over(self.style)
                else
                    self.header_style.over(self.style);
                if (is_sel_col) buf.fill(cell, " ", h_st);
                var c_rect = cell;
                if (opt.recommended and self.show_recommended and c_rect.width >= 3) {
                    c_rect = rows.left(c_rect, "★ ", h_st, buf);
                }
                rows.cut(c_rect, opt.name, h_st, buf);
                hdr = rows.skip(hdr, col_w +| 1);
            }
        }

        const body = bodyArea(area);
        if (body.isEmpty() or self.features.len == 0) return;

        var it = rows.visible(self, self.features.len, body);
        while (it.next()) |row| {
            const feat = self.features[row.index];
            const current_row = row.index == @min(self.selected, self.features.len - 1);
            const base = rows.start(self, row.rect, current_row, buf);
            var rest = rows.column(row.rect, feat.label, label_w, self.meta_style.over(base), buf);

            for (0..n_cols) |ci| {
                if (rest.isEmpty() or col_w == 0) break;
                const val = if (ci < feat.values.len) feat.values[ci] else "—";
                const v_st = if (std.mem.eql(u8, val, "yes") or std.mem.eql(u8, val, "✓"))
                    self.yes_success_style.over(base)
                else if (std.mem.eql(u8, val, "no") or std.mem.eql(u8, val, "—") or std.mem.eql(u8, val, "-"))
                    self.no_meta_style.over(base)
                else if (ci == cur_col)
                    self.header_style.over(base)
                else
                    base;
                rows.cut(rows.first(rest, col_w), val, v_st, buf);
                rest = rows.skip(rest, col_w +| 1);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "comparison table renders sticky feature column and option values" {
    var cmp: ComparisonTable = .{
        .selected_col = 1,
        .options = &.{
            .{ .name = "Lunch" },
            .{ .name = "Omakase", .recommended = true },
        },
        .features = &.{
            .{ .label = "Courses", .values = &.{ "3", "9" } },
            .{ .label = "Pairing", .values = &.{ "—", "✓" } },
        },
    };
    try expectRender(
        testing.allocator,
        30,
        3,
        cmp,
        \\feature Lunch      ★ Omakase
        \\Courses 3          9
        \\Pairing —          ✓
        ,
    );
    const area: Rect = .init(0, 0, 30, 3);
    try testing.expect(cmp.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 1), cmp.takePickedCol().?);
    try expectRender(testing.allocator, 0, 0, cmp, "");
    try expectRender(testing.allocator, 1, 1, ComparisonTable{}, "N");
}
