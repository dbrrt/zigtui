//! `PivotTable`: numbers by row and by column, with their totals.

const table_mod = @import("table.zig");
const Table = table_mod.Table;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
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

pub const PivotTable = struct {
    /// Written in the corner, such as "dish / day".
    corner: []const u8 = "",
    rows: []const []const u8,
    columns: []const []const u8,
    /// One slice per row with one value per column. Null, or a missing one,
    /// is blank.
    values: []const []const ?f64,
    decimals: u8 = 0,
    /// Add a last row and a last column with the sums.
    totals: bool = true,
    selected_row: usize = 0,
    selected_column: usize = 0,
    offset: usize = 0,
    /// First column shown after the headings.
    column_offset: usize = 0,
    focused: bool = false,
    label_width: u16 = 12,
    column_width: u16 = 8,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    total_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// Columns past this many are not shown.
    pub const max_columns = 100;

    fn columnTotal(self: *const PivotTable) usize {
        return @min(self.columns.len, max_columns) + @intFromBool(self.totals);
    }

    fn rowTotal(self: *const PivotTable) usize {
        return self.rows.len + @intFromBool(self.totals);
    }

    /// A value, or a sum in the last row or column.
    pub fn valueAt(self: *const PivotTable, row: usize, column: usize) ?f64 {
        const all_rows = row >= self.rows.len;
        const all_columns = column >= @min(self.columns.len, max_columns);
        var sum: ?f64 = null;
        for (self.values[0..@min(self.values.len, self.rows.len)], 0..) |line, r| {
            if (!all_rows and r != row) continue;
            for (line[0..@min(line.len, self.columns.len)], 0..) |value, c| {
                if (!all_columns and c != column) continue;
                if (value) |v| sum = (sum orelse 0) + v;
            }
        }
        return sum;
    }

    fn sourceCell(context: *const anyopaque, row: usize, column: usize, scratch: []u8) Content {
        const self: *const PivotTable = @ptrCast(@alignCast(context));
        if (column == 0) return .{ .text = if (row < self.rows.len) self.rows[row] else "Total" };
        const value = self.valueAt(row, column - 1) orelse return .{ .text = "" };
        var w: std.Io.Writer = .fixed(scratch);
        w.printFloat(value, .{ .mode = .decimal, .precision = self.decimals }) catch return .{ .text = "#" };
        return .{ .text = w.buffered() };
    }

    /// `slots` has to live as long as the table.
    fn table(self: *const PivotTable, slots: *[max_columns + 2]table_mod.TableColumn) Table {
        slots[0] = .{ .title = self.corner, .width = .{ .length = self.label_width } };
        const n = self.columnTotal();
        for (slots[1..][0..n], 0..) |*slot, i| slot.* = .{
            .title = if (i < @min(self.columns.len, max_columns)) self.columns[i] else "Total",
            .width = .{ .length = self.column_width },
            .alignment = .right,
        };
        return .{
            .columns = slots[0 .. n + 1],
            .source = .{ .context = self, .count = self.rowTotal(), .cellAt = sourceCell },
            .select = .cell,
            .selected = if (self.focused) self.selected_row else null,
            .selected_column = self.selected_column +| 1,
            .sideways = true,
            .frozen = 1,
            .offset = self.offset,
            .column_offset = self.column_offset,
            .style = self.style,
            .header_style = self.header_style,
            .selected_style = self.selected_style,
            .ellipsis = "…",
        };
    }

    fn take(self: *PivotTable, t: Table) void {
        self.selected_row = t.selected orelse self.selected_row;
        self.selected_column = @max(t.selected_column, 1) - 1;
        self.offset = t.offset;
        self.column_offset = t.column_offset;
    }

    /// Arrows, paging, Home and End move between the values. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *PivotTable, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        var slots: [max_columns + 2]table_mod.TableColumn = undefined;
        var t = self.table(&slots);
        t.page = @max(t.bodyArea(area).height, 1);
        if (!t.handleKey(key)) return false;
        t.selected_column = @max(t.selected_column, 1);
        t.fit(area);
        self.take(t);
        return true;
    }

    /// A left press selects a value and the wheel scrolls. Returns whether
    /// the event was consumed.
    pub fn handleMouse(self: *PivotTable, event: MouseEvent, area: Rect) bool {
        var slots: [max_columns + 2]table_mod.TableColumn = undefined;
        var t = self.table(&slots);
        if (!t.handleMouse(event, area)) return false;
        self.take(t);
        return true;
    }

    pub fn render(self: PivotTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var slots: [max_columns + 2]table_mod.TableColumn = undefined;
        const t = self.table(&slots);
        t.render(area, buf);
        for (0..t.bodyArea(area).height) |i| {
            const row = self.offset +| i;
            if (row >= self.rowTotal()) break;
            const last = self.totals and row == self.rows.len;
            for (0..self.columnTotal() + 1) |column| {
                const strong = column == 0 or last or (self.totals and column == self.columnTotal());
                if (!strong) continue;
                const cell = t.cellArea(area, row, column) orelse continue;
                buf.restyle(cell, if (column == 0 and !last) self.header_style else self.total_style);
            }
        }
    }
};

test "values, sums and moving" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var pivot: PivotTable = .{
        .corner = "dish",
        .rows = &.{ "Ramen", "Tea" },
        .columns = &.{ "Mon", "Tue", "Wed" },
        .values = &.{ &.{ 4, null, 7 }, &.{ 1.5, 2 } },
        .decimals = 1,
        .label_width = 6,
        .column_width = 5,
        .focused = true,
    };
    try expectRender(testing.allocator, 30, 4, pivot,
        \\dish     Mon   Tue   Wed Total
        \\Ramen    4.0         7.0  11.0
        \\Tea      1.5   2.0         3.5
        \\Total    5.5   2.0   7.0  14.5
    );
    const area: Rect = .init(0, 0, 18, 4);
    for ([_]Key.Code{ .right, .right, .down }) |code| try testing.expect(pivot.handleKey(.{ .code = code }, area));
    try testing.expectEqual(2, pivot.selected_column);
    try expectRender(testing.allocator, 18, 4, pivot,
        \\dish     Tue   Wed
        \\Ramen          7.0
        \\Tea      2.0
        \\Total    2.0   7.0
    );
    for (0..9) |_| _ = pivot.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(0, pivot.selected_column);
    try testing.expect(pivot.handleMouse(.{ .col = 8, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(0, pivot.selected_row);
}
