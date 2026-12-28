//! `DataGrid`: a table with cells that are edited in place.
//!
//! The grid never changes your data. It gives the new text to `commit`,
//! which stores it, or returns what is wrong with it:
//!
//! ```zig
//! fn commit(context: *anyopaque, row: usize, column: usize, text: []const u8) ?[]const u8 {
//!     const orders: *Orders = @ptrCast(@alignCast(context));
//!     orders.items[row].count = std.fmt.parseInt(u32, text, 10) catch return "Not a number";
//!     return null;
//! }
//! ```

const Table = @import("table.zig").Table;
const TextInput = @import("text_input.zig").TextInput;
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

pub const DataGrid = struct {
    /// Shows the data. Use `cells`, `rows` or a `source` as usual. Rows and
    /// columns are given to the functions as in the data, not as shown.
    table: Table,
    /// Holds the text while a cell is edited.
    input: *TextInput,
    context: *anyopaque,
    commit: *const fn (context: *anyopaque, row: usize, column: usize, text: []const u8) ?[]const u8,
    /// Marks cells that differ from what is saved.
    isChanged: ?*const fn (context: *anyopaque, row: usize, column: usize) bool = null,
    /// Which columns can be edited, one flag each. Empty for all.
    editable: []const bool = &.{},
    editing: bool = false,
    /// What was wrong with the last text.
    error_message: ?[]const u8 = null,
    focused: bool = false,
    input_style: Style = Style.default.withUnderline(),
    changed_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red),

    fn canEdit(self: *const DataGrid) bool {
        const column = self.table.selected_column;
        if (self.table.selectedRow() == null or column >= self.table.columnCount()) return false;
        return if (column < self.editable.len) self.editable[column] else self.editable.len == 0;
    }

    /// Starts editing the selected cell, with the text it shows.
    pub fn edit(self: *DataGrid) !void {
        if (!self.canEdit()) return;
        var scratch: [512]u8 = undefined;
        var joined: [512]u8 = undefined;
        const content = self.table.cellContent(self.table.selectedRow().?, self.table.selected_column, &scratch);
        var storage: [1]rich.Span = undefined;
        var n: usize = 0;
        for (content.toLine(&storage).spans) |span| {
            const part = span.text[0..@min(span.text.len, joined.len - n)];
            @memcpy(joined[n..][0..part.len], part);
            n += part.len;
        }
        try self.input.setText(joined[0..n]);
        self.error_message = null;
        self.editing = true;
    }

    /// Hands the text over. Returns whether it was taken.
    pub fn save(self: *DataGrid) bool {
        if (!self.editing) return true;
        const row = self.table.selectedRow() orelse {
            self.editing = false;
            return true;
        };
        self.error_message = self.commit(self.context, row, self.table.selected_column, self.input.text());
        self.editing = self.error_message != null;
        return !self.editing;
    }

    pub fn cancel(self: *DataGrid) void {
        self.editing = false;
        self.error_message = null;
    }

    /// Arrows move between cells. Enter or F2 edits, and typing replaces the
    /// text of the cell. While editing, Enter saves and goes down, Tab saves
    /// and goes right, and Escape cancels. Returns whether the key was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *DataGrid, key: Key, area: Rect) !bool {
        if (!self.focused) return false;
        self.table.focused = true;
        self.table.select = .cell;
        defer self.table.fit(self.tableArea(area));
        if (self.editing) {
            if (key.is(.escape)) {
                self.cancel();
            } else if (key.is(.enter) or key.is(.tab)) {
                if (self.save()) _ = self.table.handleKey(.{ .code = if (key.is(.enter)) .down else if (key.mods.shift) .left else .right });
            } else {
                self.input.focused = true;
                _ = try self.input.handleKey(key);
                self.error_message = null;
            }
            // Nothing else reacts while a cell is open.
            return true;
        }
        if (key.is(.enter) or (key.code == .f and key.code.f == 2)) {
            try self.edit();
            return self.editing;
        }
        if (key.code == .char and !key.mods.ctrl and !key.mods.alt and self.canEdit()) {
            self.input.clear();
            self.input.focused = true;
            _ = try self.input.handleKey(key);
            self.editing = true;
            return true;
        }
        return self.table.handleKey(key);
    }

    /// A press selects a cell, and a second one edits it. One elsewhere
    /// saves the open cell first. Returns whether the event was consumed.
    pub fn handleMouse(self: *DataGrid, event: MouseEvent, area: Rect) !bool {
        self.table.select = .cell;
        const inside = self.tableArea(area);
        if (self.editing) {
            const cell = self.cellArea(area);
            if (self.input.handleMouse(event, cell)) return true;
            if (event.isLeft(.press) and !self.save()) return true;
        }
        const row = self.table.selected;
        const column = self.table.selected_column;
        const consumed = self.table.handleMouse(event, inside);
        if (consumed and event.isLeft(.press) and row != null and row == self.table.selected and column == self.table.selected_column) {
            const cell = self.cellArea(area);
            if (cell.contains(event.position())) try self.edit();
        }
        return consumed;
    }

    /// The last row is for the message while something is wrong.
    fn tableArea(self: *const DataGrid, area: Rect) Rect {
        const used: u16 = if (self.error_message != null and area.height > 2) 1 else 0;
        return .init(area.x, area.y, area.width, area.height - used);
    }

    fn cellArea(self: *const DataGrid, area: Rect) Rect {
        const row = self.table.selected orelse return .{};
        return self.table.cellArea(self.tableArea(area), row, self.table.selected_column) orelse .{};
    }

    pub fn cursorPosition(self: *const DataGrid, area: Rect) ?geometry.Position {
        if (!self.focused or !self.editing) return null;
        return self.input.cursorPosition(self.cellArea(area));
    }

    pub fn render(self: DataGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var table = self.table;
        table.select = .cell;
        const inside = self.tableArea(area);
        table.render(inside, buf);
        if (self.isChanged) |isChanged| {
            const total = table.count();
            for (@min(table.offset, total)..@min(table.offset +| inside.height, total)) |row| {
                if (table.dataRow(row) >= total) continue;
                for (0..@min(table.columnCount(), Table.max_columns)) |column| {
                    if (!isChanged(self.context, table.dataRow(row), column)) continue;
                    const cell = table.cellArea(inside, row, column) orelse continue;
                    buf.restyle(cell, self.changed_style);
                }
            }
        }
        if (self.editing) {
            const cell = self.cellArea(area);
            var input = self.input;
            input.focused = self.focused;
            input.scrollToCursor(cell.width);
            var shown = input.*;
            shown.style = if (self.error_message == null) self.input_style else self.error_style.over(self.input_style);
            shown.render(cell, buf);
        }
        if (inside.height < area.height)
            _ = buf.setString(area.x, inside.bottom(), self.error_message.?, area.width, self.error_style);
    }
};

const testing = std.testing;

const Sample = struct {
    counts: [3]u32 = .{ 2, 1, 4 },
    saved: [3]u32 = .{ 2, 1, 4 },
    const names = [_][]const u8{ "Ramen", "Tea", "Tacos" };

    fn cellAt(context: *const anyopaque, row: usize, column: usize, scratch: []u8) Content {
        const self: *const Sample = @ptrCast(@alignCast(context));
        if (column == 0) return .{ .text = names[row] };
        return .{ .text = std.fmt.bufPrint(scratch, "{d}", .{self.counts[row]}) catch "" };
    }
    fn commit(context: *anyopaque, row: usize, _: usize, value: []const u8) ?[]const u8 {
        const self: *Sample = @ptrCast(@alignCast(context));
        self.counts[row] = std.fmt.parseInt(u32, value, 10) catch return "Not a number";
        return null;
    }
    fn isChanged(context: *anyopaque, row: usize, column: usize) bool {
        const self: *Sample = @ptrCast(@alignCast(context));
        return column == 1 and self.counts[row] != self.saved[row];
    }
};

test "cells are edited, checked and marked" {
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    var sample: Sample = .{};
    var grid: DataGrid = .{
        .table = .{ .header = &.{ "dish", "n" }, .source = .{ .context = &sample, .count = 3, .cellAt = Sample.cellAt }, .selected = 0, .selected_column = 1 },
        .input = &input,
        .focused = true,
        .context = &sample,
        .commit = Sample.commit,
        .isChanged = Sample.isChanged,
        .editable = &.{ false, true },
    };
    const area: Rect = .init(0, 0, 13, 5);
    _ = try grid.handleKey(.{ .code = .enter }, area);
    try testing.expectEqualStrings("2", input.text());
    _ = try grid.handleKey(.{ .code = .{ .char = 'x' } }, area);
    _ = try grid.handleKey(.{ .code = .enter }, area);
    try testing.expect(grid.editing);
    try @import("../testing.zig").expectRender(testing.allocator, 13, 5, grid, "dish   n\nRamen  2x\nTea    1\nTacos  4\nNot a number");
    _ = try grid.handleKey(.{ .code = .backspace }, area);
    _ = try grid.handleKey(.{ .code = .{ .char = '0' } }, area);
    _ = try grid.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(20, sample.counts[0]);
    try testing.expectEqual(1, grid.table.selected);

    // Typing starts over, and Escape drops it.
    _ = try grid.handleKey(.{ .code = .{ .char = '9' } }, area);
    try testing.expectEqualStrings("9", input.text());
    try testing.expect(grid.cursorPosition(area) != null);
    _ = try grid.handleKey(.{ .code = .escape }, area);
    try testing.expectEqual(1, sample.counts[1]);
    _ = try grid.handleKey(.{ .code = .left }, area);
    try testing.expect(!try grid.handleKey(.{ .code = .enter }, area));

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    grid.render(area, &buf);
    try testing.expectEqual(grid.changed_style, buf.getCell(7, 1).style);
    const press: MouseEvent = .{ .col = 7, .row = 3, .button = .left, .action = .press };
    _ = try grid.handleMouse(press, area);
    try testing.expect(!grid.editing);
    _ = try grid.handleMouse(press, area);
    try testing.expect(grid.editing);
    _ = try grid.handleMouse(.{ .col = 0, .row = 1, .button = .left, .action = .press }, area);
    try testing.expect(!grid.editing);
}
