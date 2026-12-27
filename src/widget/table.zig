//! `Table`: columns with a header row and a selectable body.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Constraint = geometry.Constraint;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
const Viewport = @import("../viewport.zig").Viewport;

pub const Table = struct {
    /// One title per column.
    header: []const []const u8 = &.{},
    /// Row-major cells; short rows are padded with blanks.
    rows: []const []const []const u8,
    /// Width rule per column. When empty, columns share the width evenly.
    widths: []const Constraint = &.{},
    selected: ?usize = null,
    offset: usize = 0,
    style: Style = .{},
    /// Style per row, replacing `style`. Rows past the end keep `style`.
    row_styles: []const Style = &.{},
    header_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    /// Blank columns between adjacent cells.
    column_spacing: u16 = 1,

    /// Columns are laid out into this many slots without allocating;
    /// extra columns are not rendered.
    pub const max_columns = 16;

    pub fn render(self: Table, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        var widths: [max_columns]u16 = undefined;
        const n = self.columnWidths(area.width, &widths);
        if (n == 0) return;

        var y = area.y;
        if (self.header.len > 0) {
            self.renderRow(self.header, widths[0..n], area, y, self.header_style, buf);
            y += 1;
        }

        var i = self.offset;
        while (i < self.rows.len and y < area.bottom()) : ({
            i += 1;
            y += 1;
        }) {
            const is_selected = self.selected == i;
            const st = if (is_selected)
                self.selected_style
            else if (i < self.row_styles.len)
                self.row_styles[i]
            else
                self.style;
            if (is_selected) buf.fill(.init(area.x, y, area.width, 1), " ", st);
            self.renderRow(self.rows[i], widths[0..n], area, y, st, buf);
        }
    }

    fn renderRow(
        self: Table,
        cells: []const []const u8,
        widths: []const u16,
        area: Rect,
        y: u16,
        style: Style,
        buf: *Buffer,
    ) void {
        var x = area.x;
        for (widths, 0..) |w, col| {
            if (x >= area.right()) break;
            if (col < cells.len) {
                _ = buf.setString(x, y, text.truncate(cells[col], w), w, style);
            }
            x += w + self.column_spacing;
        }
    }

    /// Resolves the per-column widths. Returns the number of columns.
    fn columnWidths(self: Table, total: u16, out: *[max_columns]u16) usize {
        const count = @min(self.columnCount(), max_columns);
        if (count == 0) return 0;

        const gaps = self.column_spacing * (@as(u16, @intCast(count)) - 1);
        const available = total -| gaps;

        var constraints: [max_columns]Constraint = @splat(.fill);
        const given = @min(count, self.widths.len);
        @memcpy(constraints[0..given], self.widths[0..given]);
        geometry.solve(out[0..count], available, constraints[0..count], false);
        return count;
    }

    fn columnCount(self: Table) usize {
        var n = self.header.len;
        for (self.rows) |row| n = @max(n, row.len);
        return n;
    }

    /// Adjusts `offset` so the selection is visible. `height` is the
    /// full area height; the header row is accounted for.
    pub fn scrollToSelected(self: *Table, height: u16) void {
        const body = height -| @as(u16, @intFromBool(self.header.len > 0));
        const sel = self.selected orelse return;
        self.offset = (Viewport{ .total = self.rows.len, .height = body, .offset = self.offset }).reveal(sel);
    }

    /// A left press selects the row under it, and the wheel scrolls.
    /// Returns whether the event was consumed. `area` is the one passed to
    /// `render`.
    ///
    /// The wheel moves `offset` and leaves the selection alone, so call
    /// `scrollToSelected` when a key moves the selection, not every frame.
    pub fn handleMouse(self: *Table, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const header = @as(u16, @intFromBool(self.header.len > 0));
        const body: Rect = .init(area.x, area.y + header, area.width, area.height - header);
        const view: Viewport = .{ .total = self.rows.len, .height = body.height, .offset = self.offset };
        if (event.scrolled(self.offset, view.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        self.selected = view.rowAt(body, event.position()) orelse return false;
        return true;
    }

    pub fn selectNext(self: *Table) void {
        if (self.rows.len == 0) return;
        const sel = self.selected orelse {
            self.selected = 0;
            return;
        };
        self.selected = @min(sel + 1, self.rows.len - 1);
    }

    pub fn selectPrevious(self: *Table) void {
        if (self.rows.len == 0) return;
        const sel = self.selected orelse {
            self.selected = 0;
            return;
        };
        self.selected = sel -| 1;
    }
};

const testing = std.testing;

test "table renders a header and rows" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 3));
    defer buf.deinit();

    const table = Table{
        .header = &.{ "name", "qty" },
        .rows = &.{
            &.{ "apple", "3" },
            &.{ "pear", "7" },
        },
    };
    table.render(buf.area, &buf);

    try testing.expectEqualStrings("n", buf.getCell(0, 0).bytes());
    try testing.expect(buf.getCell(0, 0).style.mods.bold);
    try testing.expectEqualStrings("a", buf.getCell(0, 1).bytes());
    try testing.expectEqualStrings("p", buf.getCell(0, 2).bytes());
}

test "explicit column widths are honored" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 2));
    defer buf.deinit();

    const table = Table{
        .header = &.{ "a", "b" },
        .rows = &.{&.{ "xxx", "yyy" }},
        .widths = &.{ .{ .length = 5 }, .fill },
        .column_spacing = 1,
    };
    table.render(buf.area, &buf);

    // Second column starts after 5 columns plus one space.
    try testing.expectEqualStrings("y", buf.getCell(6, 1).bytes());
}

test "cells are truncated to their column" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 2));
    defer buf.deinit();

    const table = Table{
        .rows = &.{&.{ "abcdefgh", "z" }},
        .widths = &.{ .{ .length = 3 }, .fill },
    };
    table.render(buf.area, &buf);

    try testing.expectEqualStrings("c", buf.getCell(2, 0).bytes());
    // Column one stops at 3 wide, so the spacer column is blank.
    try testing.expectEqualStrings(" ", buf.getCell(3, 0).bytes());
    try testing.expectEqualStrings("z", buf.getCell(4, 0).bytes());
}

test "short rows are padded rather than misaligned" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 2));
    defer buf.deinit();

    const table = Table{
        .header = &.{ "a", "b" },
        .rows = &.{&.{"only"}},
    };
    table.render(buf.area, &buf);
    try testing.expectEqualStrings("o", buf.getCell(0, 1).bytes());
}

test "scrolling accounts for the header row" {
    var table = Table{
        .header = &.{"h"},
        .rows = &.{ &.{"a"}, &.{"b"}, &.{"c"}, &.{"d"} },
        .selected = 3,
    };
    // Height 3 leaves 2 body rows, so rows 2 and 3 are shown.
    table.scrollToSelected(3);
    try testing.expectEqual(@as(usize, 2), table.offset);
}

test "row styles apply per row and yield to the selection" {
    const red = Style.default.withFg(.red);
    const table: Table = .{
        .rows = &.{ &.{"a"}, &.{"b"}, &.{"c"} },
        .row_styles = &.{ red, red },
        .selected = 1,
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 3, 3));
    defer buf.deinit();
    table.render(buf.area, &buf);
    try testing.expect(buf.getCell(0, 0).style.eql(red));
    try testing.expect(buf.getCell(0, 1).style.eql(table.selected_style));
    try testing.expect(buf.getCell(0, 2).style.eql(table.style));
}

test "a click selects the row under it" {
    const rows = [_][]const []const u8{ &.{"a"}, &.{"b"}, &.{"c"}, &.{"d"} };
    var table = Table{ .header = &.{"name"}, .rows = &rows, .offset = 1 };
    const area = Rect.init(2, 1, 6, 6);
    const press: MouseEvent = .{ .col = 3, .row = 3, .button = .left, .action = .press };

    try testing.expect(table.handleMouse(press, area));
    try testing.expectEqual(@as(?usize, 2), table.selected);

    // The header, the blank space below the rows, and outside.
    for ([_][2]u16{ .{ 3, 1 }, .{ 3, 5 }, .{ 0, 3 }, .{ 3, 7 } }) |at| {
        var miss = press;
        miss.col, miss.row = at;
        try testing.expect(!table.handleMouse(miss, area));
    }
    var right = press;
    right.button = .right;
    try testing.expect(!table.handleMouse(right, area));
    try testing.expectEqual(@as(?usize, 2), table.selected);
}

test "the wheel scrolls within the rows" {
    const rows = [_][]const []const u8{&.{"x"}} ** 10;
    var table = Table{ .header = &.{"name"}, .rows = &rows, .selected = 0 };
    const area = Rect.init(0, 0, 6, 5); // four rows under the header
    const down: MouseEvent = .{ .col = 1, .row = 1, .button = .none, .action = .scroll_down };
    var up = down;
    up.action = .scroll_up;

    for ([_]usize{ 3, 6, 6 }) |offset| {
        try testing.expect(table.handleMouse(down, area));
        try testing.expectEqual(offset, table.offset);
    }
    for ([_]usize{ 3, 0, 0 }) |offset| {
        try testing.expect(table.handleMouse(up, area));
        try testing.expectEqual(offset, table.offset);
    }
    try testing.expectEqual(@as(?usize, 0), table.selected);
}
