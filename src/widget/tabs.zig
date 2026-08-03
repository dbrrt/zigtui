//! `Tabs`: a single-line row of selectable titles.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Tabs = struct {
    titles: []const []const u8,
    selected: usize = 0,
    style: Style = .{},
    selected_style: Style = Style.default.withBold().withReverse(),
    divider: []const u8 = "│",
    /// Padding rendered on each side of every title.
    padding: u16 = 1,

    pub fn render(self: Tabs, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.titles.len == 0) return;

        const divider_width = text.width(self.divider);
        var x = area.x;
        for (self.titles, 0..) |title, i| {
            if (x >= area.right()) break;

            if (i > 0) {
                if (x + divider_width > area.right()) break;
                x = buf.setString(x, area.y, self.divider, area.right() - x, self.style);
            }

            const st = if (i == self.selected) self.selected_style else self.style;
            const shown = text.truncate(title, area.right() -| x -| (self.padding * 2));
            const slot_width = text.width(shown) + self.padding * 2;
            if (x + slot_width > area.right()) break;

            // Pad with the tab's own style so the selection highlight
            // reads as a contiguous block.
            buf.fill(.init(x, area.y, slot_width, 1), " ", st);
            _ = buf.setString(x + self.padding, area.y, shown, text.width(shown), st);
            x += slot_width;
        }
    }

    /// Advances to the next tab, wrapping around to the first.
    pub fn next(self: *Tabs) void {
        if (self.titles.len == 0) return;
        self.selected = (self.selected + 1) % self.titles.len;
    }

    /// Steps back one tab, wrapping around to the last.
    pub fn previous(self: *Tabs) void {
        if (self.titles.len == 0) return;
        self.selected = if (self.selected == 0) self.titles.len - 1 else self.selected - 1;
    }
};

test "tabs render titles with dividers" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 30, 1));
    defer buf.deinit();

    const tabs = Tabs{ .titles = &.{ "one", "two" }, .selected = 0 };
    tabs.render(buf.area, &buf);

    // " one " then the divider then " two ".
    try std.testing.expectEqualStrings("o", buf.getCell(1, 0).bytes());
    try std.testing.expectEqualStrings("│", buf.getCell(5, 0).bytes());
    try std.testing.expectEqualStrings("t", buf.getCell(7, 0).bytes());
}

test "selected tab is styled" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 30, 1));
    defer buf.deinit();

    (Tabs{ .titles = &.{ "one", "two" }, .selected = 1 }).render(buf.area, &buf);

    try std.testing.expect(!buf.getCell(1, 0).style.mods.bold);
    try std.testing.expect(buf.getCell(7, 0).style.mods.bold);
}

test "tab selection wraps in both directions" {
    var tabs = Tabs{ .titles = &.{ "a", "b", "c" } };
    tabs.previous();
    try std.testing.expectEqual(@as(usize, 2), tabs.selected);
    tabs.next();
    try std.testing.expectEqual(@as(usize, 0), tabs.selected);
}

test "tabs stop cleanly when out of room" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 7, 1));
    defer buf.deinit();

    // Only the first tab fits; the second must not be half-drawn.
    (Tabs{ .titles = &.{ "one", "two" } }).render(buf.area, &buf);
    try std.testing.expectEqualStrings("o", buf.getCell(1, 0).bytes());
    try std.testing.expectEqualStrings(" ", buf.getCell(6, 0).bytes());
}
