//! `TableStructure`: the columns of a database table, with their types and
//! keys, and what they refer to.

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

pub const TableColumn = struct {
    name: []const u8,
    type: []const u8 = "",
    key: enum { none, primary, unique, foreign, indexed } = .none,
    nullable: bool = false,
    default: []const u8 = "",
    /// Such as `tables.id`, for a foreign key.
    refers_to: []const u8 = "",
};

pub const TableStructure = struct {
    columns: []const TableColumn = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The column that was opened.
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.yellow),
    type_style: Style = Style.default.withFg(.cyan),
    link_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *TableStructure) ?usize {
        return rows.take(&self.picked);
    }

    /// Enter opens a column, for example the table it refers to.
    pub fn handleKey(self: *TableStructure, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.columns.len, area.height);
    }

    /// A double click opens a column, and the wheel scrolls.
    pub fn handleMouse(self: *TableStructure, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.columns.len);
    }

    pub fn render(self: TableStructure, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.columns.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.columns, "name", area.width / 3);
        const types = rows.widest(self.columns, "type", area.width / 4);
        var it = rows.visible(self, self.columns.len, area);
        while (it.next()) |row| {
            const col = self.columns[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.columns.len - 1), buf);
            const meta = self.meta_style.over(base);
            const sign: []const u8 = switch (col.key) {
                .none => " ",
                .primary => "◆",
                .unique => "◇",
                .foreign => "→",
                .indexed => "•",
            };
            const st = if (col.key == .foreign) self.link_style else self.key_style;
            var rest = rows.skip(rows.left(row.rect, sign, st.over(base), buf), 1);
            rest = rows.column(rest, col.name, names, if (col.key == .primary) base.withBold() else base, buf);
            rest = rows.column(rest, col.type, types, self.type_style.over(base), buf);
            rest = rows.column(rest, if (col.nullable) "null" else "", 4, meta, buf);
            if (col.refers_to.len > 0) {
                rest = rows.left(rest, "→ ", self.link_style.over(base), buf);
                rest = rows.skip(rows.left(rest, col.refers_to, self.link_style.over(base), buf), 1);
            }
            if (col.default.len > 0) rows.cut(rows.left(rest, "= ", meta, buf), col.default, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "keys, types and references" {
    var table: TableStructure = .{ .selected = 1, .columns = &.{
        .{ .name = "id", .type = "int", .key = .primary },
        .{ .name = "seat", .type = "int", .key = .foreign, .refers_to = "seats.id", .nullable = true },
        .{ .name = "paid", .type = "bool", .default = "no" },
    } };
    try expectRender(testing.allocator, 34, 3, table,
        \\◆ id   int
        \\→ seat int  null → seats.id
        \\  paid bool      = no
    );
    try testing.expect(table.handleKey(.{ .code = .enter }, .init(0, 0, 34, 3)));
    try testing.expectEqual(1, table.takePicked());
    try testing.expectEqual(null, table.takePicked());
}
