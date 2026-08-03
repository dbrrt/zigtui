//! `List`: a vertical list with selection and scrolling.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const List = struct {
    items: []const []const u8,
    /// Index of the selected item, or null for no selection.
    selected: ?usize = null,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    /// Rendered in front of the selected item; blank space of the same
    /// width is reserved in front of the others so text stays aligned.
    highlight_symbol: []const u8 = "> ",
    /// First visible item, for scrolling.
    offset: usize = 0,

    pub fn render(self: List, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const symbol_width = text.width(self.highlight_symbol);

        var y = area.y;
        var i = self.offset;
        while (i < self.items.len and y < area.bottom()) : ({
            i += 1;
            y += 1;
        }) {
            const is_selected = self.selected == i;
            const st = if (is_selected) self.selected_style else self.style;

            // Paint the whole row so the selection highlight spans it.
            if (is_selected) buf.fill(.init(area.x, y, area.width, 1), " ", st);

            var x = area.x;
            if (is_selected) {
                x = buf.setString(x, y, self.highlight_symbol, symbol_width, st);
            } else {
                x += symbol_width;
            }
            _ = buf.setString(x, y, self.items[i], area.width -| symbol_width, st);
        }
    }

    /// Adjusts `offset` so `selected` is visible within `height` rows.
    /// Call before rendering when the selection has moved.
    pub fn scrollToSelected(self: *List, height: u16) void {
        if (height == 0) return;
        const sel = self.selected orelse return;
        if (sel < self.offset) {
            self.offset = sel;
        } else if (sel >= self.offset + height) {
            self.offset = sel - height + 1;
        }
    }

    /// Moves the selection down one item, stopping at the end.
    pub fn selectNext(self: *List) void {
        if (self.items.len == 0) return;
        const sel = self.selected orelse {
            self.selected = 0;
            return;
        };
        self.selected = @min(sel + 1, self.items.len - 1);
    }

    /// Moves the selection up one item, stopping at the start.
    pub fn selectPrevious(self: *List) void {
        if (self.items.len == 0) return;
        const sel = self.selected orelse {
            self.selected = 0;
            return;
        };
        self.selected = sel -| 1;
    }
};

test "list highlights selection" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    const list = List{ .items = &.{ "one", "two", "three" }, .selected = 1 };
    list.render(buf.area, &buf);

    try std.testing.expectEqualStrings(">", buf.getCell(0, 1).bytes());
    try std.testing.expectEqualStrings("t", buf.getCell(2, 1).bytes());
    try std.testing.expect(buf.getCell(2, 1).style.mods.reverse);
    try std.testing.expect(!buf.getCell(2, 0).style.mods.reverse);
}

test "selection movement clamps at both ends" {
    var list = List{ .items = &.{ "a", "b" }, .selected = 0 };
    list.selectPrevious();
    try std.testing.expectEqual(@as(?usize, 0), list.selected);
    list.selectNext();
    list.selectNext();
    try std.testing.expectEqual(@as(?usize, 1), list.selected);
}

test "scrolling keeps the selection visible" {
    var list = List{ .items = &.{ "a", "b", "c", "d", "e" }, .selected = 4 };
    list.scrollToSelected(2);
    try std.testing.expectEqual(@as(usize, 3), list.offset);

    list.selected = 0;
    list.scrollToSelected(2);
    try std.testing.expectEqual(@as(usize, 0), list.offset);
}
