//! `GroupedTable`: rows under headings that fold, with subtotals.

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

pub const TableGroup = struct {
    title: []const u8,
    /// The rows of the source that belong to it.
    first: usize,
    count: usize,
    /// Subtotals, one per column. That of the first column is not shown,
    /// as the title goes there.
    totals: []const []const u8 = &.{},
};

pub const GroupedTable = struct {
    columns: []const table_mod.TableColumn,
    source: table_mod.TableSource,
    groups: []const TableGroup,
    /// Which groups are folded, one flag each, owned by the caller.
    folded: []bool,
    /// Row as shown, headings included.
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    heading_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",

    pub const Row = union(enum) {
        /// Index of a group.
        heading: usize,
        /// Index in the source.
        data: usize,
    };

    fn isFolded(self: *const GroupedTable, group: usize) bool {
        return group < self.folded.len and self.folded[group];
    }

    pub fn rowCount(self: *const GroupedTable) usize {
        var n: usize = 0;
        for (self.groups, 0..) |group, g| n = n +| 1 +| if (self.isFolded(g)) 0 else group.count;
        return n;
    }

    /// What is at a row as shown.
    pub fn rowAt(self: *const GroupedTable, index: usize) ?Row {
        var left = index;
        for (self.groups, 0..) |group, g| {
            if (left == 0) return .{ .heading = g };
            left -= 1;
            const n = if (self.isFolded(g)) 0 else group.count;
            if (left < n) return .{ .data = group.first +| left };
            left -= n;
        }
        return null;
    }

    fn rowOfHeading(self: *const GroupedTable, group: usize) usize {
        var n: usize = 0;
        for (self.groups[0..group], 0..) |other, g| n = n +| 1 +| if (self.isFolded(g)) 0 else other.count;
        return n;
    }

    pub fn setFolded(self: *GroupedTable, group: usize, folded: bool) void {
        if (group >= self.folded.len or self.folded[group] == folded) return;
        const heading = self.rowOfHeading(group);
        const n = self.groups[group].count;
        self.folded[group] = folded;
        // The selection stays on its row, or goes to the heading.
        if (self.selected <= heading) return;
        self.selected = if (!folded) self.selected +| n else if (self.selected <= heading +| n) heading else self.selected - n;
    }

    fn table(self: *const GroupedTable) Table {
        return .{
            .columns = self.columns,
            .source = .{ .context = self, .count = self.rowCount(), .cellAt = sourceCell },
            .selected = self.selected,
            .offset = self.offset,
            .style = self.style,
            .header_style = self.header_style,
            .selected_style = self.selected_style,
            .ellipsis = "…",
        };
    }

    fn sourceCell(context: *const anyopaque, row: usize, column: usize, scratch: []u8) Content {
        const self: *const GroupedTable = @ptrCast(@alignCast(context));
        switch (self.rowAt(row) orelse return .{ .text = "" }) {
            .heading => |g| {
                const group = self.groups[g];
                if (column > 0) return .{ .text = if (column < group.totals.len) group.totals[column] else "" };
                const symbol = if (self.isFolded(g)) self.collapsed_symbol else self.expanded_symbol;
                return .{ .text = std.fmt.bufPrint(scratch, "{s}{s} ({d})", .{ symbol, group.title, group.count }) catch group.title };
            },
            // A group may still count rows that are gone.
            .data => |i| return if (i >= self.source.count) .{ .text = "" } else self.source.cellAt(self.source.context, i, column, scratch),
        }
    }

    /// Up, Down and paging move. On a heading, Enter and Space fold, Right
    /// opens and Left closes, and Left on a row goes to its heading. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *GroupedTable, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        const row = self.rowAt(self.selected) orelse return false;
        if (key.is(.left)) {
            switch (row) {
                .heading => |g| self.setFolded(g, true),
                .data => {
                    var to: usize = 0;
                    for (0..self.groups.len) |g| {
                        const heading = self.rowOfHeading(g);
                        if (heading < self.selected) to = heading;
                    }
                    self.selected = to;
                },
            }
        } else if (row == .heading and key.is(.right)) {
            self.setFolded(row.heading, false);
        } else if (row == .heading and (key.is(.enter) or key.matches(' ', .{}))) {
            self.setFolded(row.heading, !self.isFolded(row.heading));
        } else {
            var t = self.table();
            t.page = @max(t.bodyArea(area).height, 1);
            // Without `sideways` there is nothing to do for Right.
            if (!t.handleKey(key)) return false;
            self.selected = t.selected orelse 0;
        }
        var t = self.table();
        t.scrollToSelected(area.height);
        self.offset = @min(t.offset, self.rowCount() -| t.page);
        return true;
    }

    /// A left press selects, and folds when it is on the symbol of a
    /// heading. The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *GroupedTable, event: MouseEvent, area: Rect) bool {
        var t = self.table();
        if (!t.handleMouse(event, area)) return false;
        self.offset = t.offset;
        self.selected = t.selected orelse self.selected;
        if (!event.isLeft(.press) or event.col >= area.x + text.width(self.expanded_symbol)) return true;
        const row = self.rowAt(self.selected) orelse return true;
        if (row == .heading) self.setFolded(row.heading, !self.isFolded(row.heading));
        return true;
    }

    pub fn render(self: GroupedTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const t = self.table();
        t.render(area, buf);
        const body = t.bodyArea(area);
        for (0..body.height) |i| {
            const row = self.rowAt(self.offset +| i) orelse return;
            if (row == .heading) buf.restyle(.init(body.x, body.y + @as(u16, @intCast(i)), body.width, 1), self.heading_style);
        }
    }
};

test "groups fold and keep the selection" {
    const testing = std.testing;
    const Menu = struct {
        const rows = [_][2][]const u8{ .{ "Ramen", "12" }, .{ "Tacos", "9" }, .{ "Tea", "3" } };
        fn cellAt(_: *const anyopaque, row: usize, column: usize, _: []u8) Content {
            return .{ .text = rows[row][column] };
        }
    };
    var folded = [_]bool{ false, false };
    var view: GroupedTable = .{
        .columns = &.{ .{ .title = "dish" }, .{ .title = "price", .width = .{ .length = 5 }, .alignment = .right } },
        .source = .{ .context = &folded, .count = 3, .cellAt = Menu.cellAt },
        .groups = &.{ .{ .title = "Mains", .first = 0, .count = 2, .totals = &.{ "", "21" } }, .{ .title = "Drinks", .first = 2, .count = 1 } },
        .folded = &folded,
        .selected = 4,
    };
    const area: Rect = .init(0, 0, 18, 6);
    try @import("../testing.zig").expectRender(testing.allocator, 18, 6, view,
        \\dish         price
        \\▾ Mains (2)     21
        \\Ramen           12
        \\Tacos            9
        \\▾ Drinks (1)
        \\Tea              3
    );
    view.setFolded(0, true);
    try testing.expectEqual(GroupedTable.Row{ .data = 2 }, view.rowAt(view.selected).?);
    _ = view.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(1, view.selected);
    _ = view.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(2, view.rowCount());
    try testing.expect(view.handleMouse(.{ .col = 0, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(4, view.rowCount());
    view.selected = 2;
    view.setFolded(0, true);
    try testing.expectEqual(0, view.selected);
    try testing.expectEqual(null, view.rowAt(9));
}
