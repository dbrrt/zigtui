//! `Table`: columns with a header row and a selectable body.
//!
//! The simple form is `header`, `rows` and `widths`, all plain strings.
//! `columns` replaces the first and last of those and adds options per
//! column. `cells` holds styled content, and a `source` makes each cell when
//! it is needed.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");
const viewport = @import("../viewport.zig");

const Buffer = buffer_mod.Buffer;
const Constraint = geometry.Constraint;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
const Viewport = viewport.Viewport;

pub const TableColumn = struct {
    title: []const u8 = "",
    width: Constraint = .fill,
    alignment: rich.Alignment = .left,
    hidden: bool = false,
    /// Continue long cells on further lines, making the row higher. Draw
    /// such a table with `fit`.
    wrap: bool = false,
};

/// Makes cells on demand, so a long table costs only what is on screen.
pub const TableSource = struct {
    context: *const anyopaque,
    count: usize,
    /// The content of a cell. Text can be formatted into `scratch`, which
    /// is valid until the next call.
    cellAt: *const fn (context: *const anyopaque, row: usize, column: usize, scratch: []u8) Content,
};

pub const TableSort = struct { column: usize, descending: bool = false };

pub const Table = struct {
    /// One title per column.
    header: []const []const u8 = &.{},
    /// Row-major cells; short rows are padded with blanks.
    rows: []const []const []const u8 = &.{},
    /// Width rule per column. When empty, columns share the width evenly.
    widths: []const Constraint = &.{},
    /// Used instead of `header` and `widths` when not empty.
    columns: []const TableColumn = &.{},
    /// Used instead of `rows` when not empty.
    cells: []const []const Content = &.{},
    /// Used instead of both. Needs `columns` or a `header`.
    source: ?TableSource = null,
    /// Stays below the body, for totals.
    footer: []const []const u8 = &.{},

    /// The selected row, counted as shown. `selectedRow` gives its index in
    /// the data.
    selected: ?usize = null,
    selected_column: usize = 0,
    /// What the selection covers.
    select: enum { row, column, cell } = .row,
    /// Whether `handleKey` reacts.
    focused: bool = true,
    offset: usize = 0,
    /// Rows Page Up and Page Down move by. Scrolling keeps it current.
    page: u16 = 10,

    /// Indexes of the rows in the order to show them, see `applySort`.
    order: ?[]const usize = null,
    /// Marks the header of a column.
    sort: ?TableSort = null,
    /// A click on a title changes `sort`. Call `applySort` when it did.
    sortable: bool = false,

    /// Let columns keep their full width and scroll sideways, instead of
    /// fitting them in. A `.fill` column then takes `fill_width`.
    sideways: bool = false,
    fill_width: u16 = 16,
    /// First column shown after the frozen ones.
    column_offset: usize = 0,
    /// Columns that stay in place at the left.
    frozen: usize = 0,
    /// Widths the user chose, one per column, 0 for none. When given, the
    /// gap after a title can be dragged.
    resized: []u16 = &.{},
    dragging: ?usize = null,

    style: Style = .{},
    /// Style per row, replacing `style`. Rows past the end keep `style`.
    row_styles: []const Style = &.{},
    header_style: Style = Style.default.withBold(),
    footer_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    /// Blank columns between adjacent cells.
    column_gap: u16 = 1,
    /// Marks a cell that was cut.
    ellipsis: []const u8 = "",

    /// Columns are laid out into this many slots without allocating;
    /// extra columns are not rendered.
    pub const max_columns = 128;

    pub fn count(self: Table) usize {
        if (self.source) |source| return source.count;
        return if (self.cells.len > 0) self.cells.len else self.rows.len;
    }

    /// The index in the data of a row as shown.
    pub fn dataRow(self: Table, row: usize) usize {
        const order = self.order orelse return row;
        return if (row < order.len) order[row] else row;
    }

    /// The index in the data of the selected row.
    pub fn selectedRow(self: Table) ?usize {
        const sel = self.selected orelse return null;
        if (sel >= self.count()) return null;
        const row = self.dataRow(sel);
        return if (row < self.count()) row else null;
    }

    /// The content of a cell, by its row in the data. `scratch` may hold its
    /// text. Blank for a row that is not there, such as one that `order` still
    /// lists.
    pub fn cellContent(self: Table, data_row: usize, column: usize, scratch: []u8) Content {
        if (data_row >= self.count()) return .{ .text = "" };
        if (self.source) |source| return source.cellAt(source.context, data_row, column, scratch);
        if (self.cells.len > 0) {
            const row = self.cells[data_row];
            return if (column < row.len) row[column] else .{ .text = "" };
        }
        const row = self.rows[data_row];
        return .{ .text = if (column < row.len) row[column] else "" };
    }

    fn columnAt(self: Table, i: usize) TableColumn {
        if (self.columns.len > 0) return self.columns[i];
        return .{
            .title = if (i < self.header.len) self.header[i] else "",
            .width = if (i < self.widths.len) self.widths[i] else .fill,
        };
    }

    pub fn columnCount(self: Table) usize {
        if (self.columns.len > 0) return self.columns.len;
        var n = self.header.len;
        if (self.source == null) {
            for (self.rows) |row| n = @max(n, row.len);
            for (self.cells) |row| n = @max(n, row.len);
        }
        return n;
    }

    fn hasHeader(self: Table) bool {
        if (self.header.len > 0) return true;
        for (self.columns) |column| if (column.title.len > 0) return true;
        return false;
    }

    /// Where the rows go, between the header and the footer.
    pub fn bodyArea(self: Table, area: Rect) Rect {
        const top: u16 = @min(area.height, @intFromBool(self.hasHeader()));
        const bottom: u16 = @intFromBool(self.footer.len > 0 and area.height > top + 1);
        return .init(area.x, area.y + top, area.width, area.height - top - bottom);
    }

    const Slot = struct { column: usize, x: u16, width: u16, whole: bool };

    /// The columns on screen, left to right.
    const Layout = struct {
        slots: [max_columns]Slot = undefined,
        len: usize = 0,

        fn items(self: *const Layout) []const Slot {
            return self.slots[0..self.len];
        }
    };

    fn layout(self: Table, area: Rect) Layout {
        var visible: [max_columns]usize = undefined;
        var constraints: [max_columns]Constraint = undefined;
        var n: usize = 0;
        for (0..@min(self.columnCount(), max_columns)) |i| {
            const column = self.columnAt(i);
            if (column.hidden) continue;
            visible[n] = i;
            constraints[n] = if (i < self.resized.len and self.resized[i] > 0)
                .{ .length = self.resized[i] }
            else
                column.width;
            n += 1;
        }
        var out: Layout = .{};
        if (n == 0) return out;

        const gaps = @as(u32, self.column_gap) * (n - 1);
        const available = area.width -| std.math.lossyCast(u16, gaps);
        var sizes: [max_columns]u16 = undefined;
        if (self.sideways) {
            for (constraints[0..n], sizes[0..n]) |*c, *size| {
                if (c.* == .fill or c.* == .weight) c.* = .{ .length = self.fill_width };
                if (c.* == .max) c.* = .{ .length = c.max };
                var one: [1]u16 = undefined;
                geometry.solve(&one, area.width, &.{c.*}, false);
                size.* = one[0];
            }
        } else geometry.solve(sizes[0..n], available, constraints[0..n], false);

        var x = area.x;
        for (visible[0..n], sizes[0..n]) |i, size| {
            if (self.sideways and i >= self.frozen and i < self.column_offset) continue;
            if (x >= area.right()) break;
            out.slots[out.len] = .{ .column = i, .x = x, .width = @min(size, area.right() - x), .whole = size <= area.right() - x };
            out.len += 1;
            x = x +| size +| self.column_gap;
        }
        return out;
    }

    /// Heights of the rows, for scrolling.
    const Rows = struct {
        table: *const Table,
        slots: []const Slot,

        pub fn heightOf(self: Rows, row: usize) u16 {
            var height: u16 = 1;
            for (self.slots) |slot| {
                if (!self.table.columnAt(slot.column).wrap) continue;
                var scratch: [512]u8 = undefined;
                const content = self.table.cellContent(self.table.dataRow(row), slot.column, &scratch);
                height = @max(height, content.wrappedHeight(slot.width));
            }
            return height;
        }
    };

    pub fn render(self: Table, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const columns = self.layout(area);
        if (columns.len == 0) return;
        const inside = self.bodyArea(area);

        if (inside.y > area.y) {
            for (columns.items()) |slot| self.renderTitle(slot, area.y, buf);
        }
        if (inside.bottom() < area.bottom()) {
            for (columns.items()) |slot| {
                if (slot.column >= self.footer.len) continue;
                (Content{ .text = self.footer[slot.column] }).draw(
                    .init(slot.x, inside.bottom(), slot.width, 1),
                    buf,
                    self.footer_style,
                    self.columnAt(slot.column).alignment,
                    self.ellipsis,
                );
            }
        }

        const rows: Rows = .{ .table = &self, .slots = columns.items() };
        const total = self.count();
        var y = inside.y;
        var row = self.offset;
        while (row < total and y < inside.bottom()) : (row += 1) {
            const height = @min(rows.heightOf(row), inside.bottom() - y);
            const data_row = self.dataRow(row);
            const base = if (data_row < self.row_styles.len) self.row_styles[data_row] else self.style;
            const row_selected = self.selected == row;
            if (row_selected and self.select == .row)
                buf.fill(.init(area.x, y, area.width, height), " ", self.selected_style);

            for (columns.items()) |slot| {
                const here = slot.column == self.selected_column;
                const is_selected = switch (self.select) {
                    .row => row_selected,
                    .column => here,
                    .cell => here and row_selected,
                };
                const st = if (is_selected) self.selected_style else base;
                const at: Rect = .init(slot.x, y, slot.width, height);
                if (is_selected and self.select != .row) buf.fill(at, " ", st);

                var scratch: [512]u8 = undefined;
                const content = self.cellContent(data_row, slot.column, &scratch);
                const column = self.columnAt(slot.column);
                if (column.wrap) {
                    content.drawWrapped(at, buf, st, column.alignment);
                } else content.draw(.init(at.x, at.y, at.width, 1), buf, st, column.alignment, self.ellipsis);
            }
            y += height;
        }
    }

    /// Where the cell of a row, as shown, and a column is drawn. Null when it
    /// is not on screen.
    pub fn cellArea(self: Table, area: Rect, row: usize, column: usize) ?Rect {
        if (area.isEmpty() or row < self.offset or row >= self.count()) return null;
        const columns = self.layout(area);
        const inside = self.bodyArea(area);
        const slot = for (columns.items()) |slot| {
            if (slot.column == column) break slot;
        } else return null;
        const rows: Rows = .{ .table = &self, .slots = columns.items() };
        var y: u32 = inside.y;
        for (self.offset..row) |above| {
            y += rows.heightOf(above);
            if (y >= inside.bottom()) return null;
        }
        if (y >= inside.bottom()) return null;
        const top: u16 = @intCast(y);
        return .init(slot.x, top, slot.width, @min(rows.heightOf(row), inside.bottom() - top));
    }

    fn renderTitle(self: Table, slot: Slot, y: u16, buf: *Buffer) void {
        const column = self.columnAt(slot.column);
        var at: Rect = .init(slot.x, y, slot.width, 1);
        if (self.sort) |sort| if (sort.column == slot.column and at.width >= 2) {
            // Next to the title, or in its place at the edge.
            at.width -= 2;
            const title_end = @min(text.width(column.title), at.width);
            const mark = if (sort.descending) "▼" else "▲";
            _ = buf.setString(rich.alignedX(column.alignment, at, title_end) + title_end + 1, y, mark, 1, self.header_style);
        };
        (Content{ .text = column.title }).draw(at, buf, self.header_style, column.alignment, self.ellipsis);
    }

    /// Adjusts `offset` so the selection is visible. `height` is the
    /// full area height; the header and footer are accounted for.
    ///
    /// Use `fit` for a table with wrapped cells or `sideways`.
    pub fn scrollToSelected(self: *Table, height: u16) void {
        const rows = self.bodyArea(.init(0, 0, 1, height)).height;
        self.page = @max(rows, 1);
        const sel = self.selected orelse return;
        self.offset = (Viewport{ .total = self.count(), .height = rows, .offset = self.offset }).reveal(sel);
    }

    /// Scrolls down and sideways so the selection is visible in `area`.
    pub fn fit(self: *Table, area: Rect) void {
        if (area.isEmpty()) return;
        const inside = self.bodyArea(area);
        if (self.sideways and self.select != .row and self.selected_column >= self.frozen and self.selected_column < self.columnCount()) {
            if (self.selected_column < self.column_offset) self.column_offset = self.selected_column;
            while (self.column_offset < self.selected_column and !self.showsWhole(self.selected_column, area))
                self.column_offset += 1;
        }
        const columns = self.layout(area);
        const rows: Rows = .{ .table = self, .slots = columns.items() };
        self.page = @max(inside.height, 1);
        const sel = self.selected orelse return;
        if (sel < self.count()) self.offset = viewport.revealUneven(rows, sel, inside.height, self.offset);
    }

    fn showsWhole(self: Table, column: usize, area: Rect) bool {
        const columns = self.layout(area);
        for (columns.items()) |slot| {
            // One that is wider than the area is never whole.
            if (slot.column == column) return slot.whole or slot.x == area.x;
        }
        return false;
    }

    /// Arrows, Page Up and Down, Home and End move the selection. Left and
    /// Right move by column, or scroll a `sideways` table. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Table, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.left) or key.is(.right)) {
            if (key.mods.ctrl or key.mods.alt) return false;
            if (self.select != .row) {
                self.selected_column = self.nextColumn(self.selected_column, key.is(.left));
                return true;
            }
            if (!self.sideways) return false;
            self.column_offset = self.nextColumn(@max(self.column_offset, self.frozen), key.is(.left));
            return true;
        }
        const move = Viewport.Move.fromKey(key) orelse return false;
        const total = self.count();
        if (total == 0) return true;
        const view: Viewport = .{ .total = total, .height = self.page };
        self.selected = if (self.selected) |sel| view.moved(sel, move) else if (move == .last) total - 1 else 0;
        return true;
    }

    /// The nearest column that is not hidden, or the same one at the end.
    fn nextColumn(self: Table, from: usize, left: bool) usize {
        const n = self.columnCount();
        var i = @min(from, n);
        while (true) {
            if (left and i == 0) return from;
            i = if (left) i - 1 else i + 1;
            if (i >= n) return from;
            if (!self.columnAt(i).hidden) return i;
        }
    }

    /// A left press selects what is under it, and the wheel scrolls. In the
    /// header, a press on a title sorts and a drag on a gap resizes, if
    /// `sortable` and `resized` allow it. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    ///
    /// The wheel moves `offset` and leaves the selection alone, so call
    /// `scrollToSelected` when a key moves the selection, not every frame.
    pub fn handleMouse(self: *Table, event: MouseEvent, area: Rect) bool {
        const columns = self.layout(area);
        if (self.dragging) |column| {
            if (event.isLeft(.drag)) {
                for (columns.items()) |slot| {
                    if (slot.column == column) self.resized[column] = @max(1, event.col -| slot.x);
                }
                return true;
            }
            self.dragging = null;
            if (event.isLeft(.release)) return true;
        }
        if (!area.contains(event.position())) return false;
        const inside = self.bodyArea(area);
        const rows: Rows = .{ .table = self, .slots = columns.items() };
        if (event.scrolled(self.offset, viewport.unevenMaxOffset(rows, self.count(), inside.height))) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;

        if (event.row < inside.y) {
            for (columns.items()) |slot| {
                if (event.col >= slot.x and event.col < slot.x + slot.width) {
                    if (!self.sortable) return false;
                    const again = self.sort != null and self.sort.?.column == slot.column;
                    self.sort = .{ .column = slot.column, .descending = again and !self.sort.?.descending };
                    return true;
                }
                if (event.col >= slot.x + slot.width and event.col < slot.x + slot.width +| self.column_gap and
                    slot.column < self.resized.len)
                {
                    self.dragging = slot.column;
                    return true;
                }
            }
            return false;
        }

        if (!inside.contains(event.position())) return false;
        const row = viewport.unevenRowAt(rows, self.count(), self.offset, event.row - inside.y) orelse return false;
        if (self.select != .row) {
            for (columns.items()) |slot| {
                if (event.col >= slot.x and event.col < slot.x + slot.width) self.selected_column = slot.column;
            }
        }
        self.selected = row;
        return true;
    }

    /// Fills `order`, one entry per row, by the column in `sort`, and shows
    /// the rows that way. The data stays where it is, and the selection on
    /// the same row of it. Without a `sort` it is the order of the data.
    ///
    /// Numbers sort by value and everything else as text, ignoring the case
    /// of ASCII letters. Rows that are equal keep their order.
    pub fn applySort(self: *Table, order: []usize) void {
        std.debug.assert(order.len == self.count());
        const selected_data = self.selectedRow();
        for (order, 0..) |*o, i| o.* = i;
        if (self.sort) |sort| std.sort.block(usize, order, SortContext{ .table = self, .sort = sort }, SortContext.lessThan);
        self.order = order;
        if (selected_data) |row| self.selected = std.mem.indexOfScalar(usize, order, row);
    }

    const SortContext = struct {
        table: *const Table,
        sort: TableSort,

        fn lessThan(self: SortContext, a: usize, b: usize) bool {
            var scratch: [2][512]u8 = undefined;
            const left = firstText(self.table.cellContent(a, self.sort.column, &scratch[0]));
            const right = firstText(self.table.cellContent(b, self.sort.column, &scratch[1]));
            const wanted: std.math.Order = if (self.sort.descending) .gt else .lt;
            return compare(left, right) == wanted;
        }

        fn firstText(content: Content) []const u8 {
            return switch (content) {
                .text => |t| t,
                .line => |line| for (line.spans) |span| {
                    if (span.text.len > 0) break span.text;
                } else "",
            };
        }

        /// Numbers come before text, so mixed columns have one order too.
        fn compare(a: []const u8, b: []const u8) std.math.Order {
            const x = number(a);
            const y = number(b);
            if (x != null and y != null) return std.math.order(x.?, y.?);
            if (x != null) return .lt;
            if (y != null) return .gt;
            return std.ascii.orderIgnoreCase(a, b);
        }

        fn number(s: []const u8) ?f64 {
            const n = std.fmt.parseFloat(f64, std.mem.trim(u8, s, " ")) catch return null;
            return if (std.math.isNan(n)) null else n;
        }
    };

    pub fn selectNext(self: *Table) void {
        self.step(.down);
    }

    pub fn selectPrevious(self: *Table) void {
        self.step(.up);
    }

    fn step(self: *Table, move: Viewport.Move) void {
        const total = self.count();
        if (total == 0) return;
        const sel = self.selected orelse {
            self.selected = 0;
            return;
        };
        self.selected = (Viewport{ .total = total, .height = 1 }).moved(sel, move);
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
        .column_gap = 1,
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

const expectRender = @import("../testing.zig").expectRender;

const stock = [_][]const []const u8{ &.{ "Tacos", "9", "hot" }, &.{ "pho", "31", "clear soup" }, &.{ "Ramen", "12", "" } };
const stock_columns = [_]TableColumn{
    .{ .title = "dish", .width = .{ .length = 7 } },
    .{ .title = "qty", .width = .{ .length = 5 }, .alignment = .right },
    .{ .title = "note", .width = .{ .length = 5 }, .wrap = true },
};

test "columns align, wrap and total" {
    const table: Table = .{ .columns = &stock_columns, .rows = &stock, .footer = &.{ "all", "52" } };
    try expectRender(testing.allocator, 19, 7, table,
        \\dish      qty note
        \\Tacos       9 hot
        \\pho        31 clear
        \\              soup
        \\Ramen      12
        \\
        \\all        52
    );
}

test "sorting orders by value and keeps the selected row" {
    var table: Table = .{ .columns = &stock_columns, .rows = &stock, .selected = 1, .sortable = true };
    var order: [3]usize = undefined;
    const area: Rect = .init(0, 0, 19, 6);
    const title: MouseEvent = .{ .col = 9, .row = 0, .button = .left, .action = .press };

    try testing.expect(table.handleMouse(title, area));
    table.applySort(&order);
    try testing.expectEqualSlices(usize, &.{ 0, 2, 1 }, &order);
    try testing.expectEqual(2, table.selected);
    try testing.expectEqual(1, table.selectedRow());

    _ = table.handleMouse(title, area);
    table.applySort(&order);
    try testing.expectEqualSlices(usize, &.{ 1, 2, 0 }, &order);
    try expectRender(testing.allocator, 19, 2, table, "dish    qty ▼ note\npho        31 clear");

    table.sort = .{ .column = 0 };
    table.applySort(&order);
    try testing.expectEqualSlices(usize, &.{ 1, 2, 0 }, &order);
}

test "sideways scrolling follows the selected cell and keeps frozen columns" {
    const columns = [_]TableColumn{
        .{ .title = "id", .width = .{ .length = 2 } },
        .{ .title = "aaaa", .width = .{ .length = 4 } },
        .{ .title = "gone", .hidden = true },
        .{ .title = "bbbb", .width = .{ .length = 4 } },
        .{ .title = "cccc", .width = .{ .length = 4 } },
    };
    var table: Table = .{ .columns = &columns, .rows = &.{&.{ "1", "2", "3", "4", "5" }}, .sideways = true, .frozen = 1, .select = .cell, .selected = 0 };
    const area: Rect = .init(0, 0, 9, 2);
    try expectRender(testing.allocator, 9, 2, table, "id aaaa b\n1  2    4");
    for (0..5) |_| try testing.expect(table.handleKey(.{ .code = .right }));
    try testing.expectEqual(4, table.selected_column);
    table.fit(area);
    try expectRender(testing.allocator, 9, 2, table, "id cccc\n1  5");
    _ = table.handleKey(.{ .code = .left });
    try testing.expectEqual(3, table.selected_column);
    table.fit(area);
    try expectRender(testing.allocator, 9, 2, table, "id bbbb c\n1  4    5");
}

test "dragging the gap after a title resizes the column" {
    var resized: [3]u16 = @splat(0);
    var table: Table = .{ .columns = &stock_columns, .rows = &stock, .resized = &resized };
    const area: Rect = .init(2, 0, 25, 4);
    try testing.expect(table.handleMouse(.{ .col = 9, .row = 0, .button = .left, .action = .press }, area));
    try testing.expect(table.handleMouse(.{ .col = 12, .row = 9, .button = .left, .action = .drag }, area));
    try testing.expectEqual(10, resized[0]);
    _ = table.handleMouse(.{ .col = 0, .row = 0, .button = .left, .action = .drag }, area);
    try testing.expectEqual(1, resized[0]);
    try testing.expect(table.handleMouse(.{ .col = 0, .row = 0, .button = .left, .action = .release }, area));
    try testing.expect(!table.handleMouse(.{ .col = 0, .row = 0, .button = .left, .action = .drag }, area));
}

test "rows and cells on demand" {
    const Squares = struct {
        fn at(_: *const anyopaque, row: usize, column: usize, scratch: []u8) Content {
            const n = if (column == 0) row else row * row;
            return .{ .text = std.fmt.bufPrint(scratch, "{d}", .{n}) catch "" };
        }
    };
    var table: Table = .{ .header = &.{ "n", "n²" }, .source = .{ .context = undefined, .count = 100_000, .cellAt = Squares.at } };
    try testing.expect(table.handleKey(.{ .code = .end }));
    table.scrollToSelected(3);
    try expectRender(testing.allocator, 21, 3, table, "n          n²\n99998      9999600004\n99999      9999800001");
    table.scrollToSelected(5);
    _ = table.handleKey(.{ .code = .page_up });
    try testing.expectEqual(99_995, table.selected);
}

test "the area of a cell follows scrolling, and is null off screen" {
    const table: Table = .{ .header = &.{ "a", "b" }, .rows = &.{ &.{ "1", "2" }, &.{ "3", "4" }, &.{ "5", "6" } }, .offset = 1 };
    const area: Rect = .init(1, 1, 9, 2);
    try testing.expectEqual(Rect.init(6, 2, 4, 1), table.cellArea(area, 1, 1).?);
    try testing.expectEqual(null, table.cellArea(area, 0, 1));
    try testing.expectEqual(null, table.cellArea(area, 2, 1));
    try testing.expectEqual(null, table.cellArea(area, 1, 2));
}
