//! `Tabs`: a single-line row of selectable titles.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Tabs = struct {
    titles: []const []const u8,
    /// Short text after each title, such as a count. May be shorter than
    /// `titles`, and empty entries are left out.
    badges: []const []const u8 = &.{},
    selected: usize = 0,
    /// First tab shown. `scrollToSelected` moves it.
    offset: usize = 0,
    /// Whether `handleKey` reacts.
    focused: bool = true,
    style: Style = .{},
    selected_style: Style = Style.default.withBold().withReverse(),
    badge_style: Style = Style.default.withDim(),
    divider: []const u8 = "│",
    /// Padding rendered on each side of every title.
    padding: u16 = 1,
    /// Arrows at the ends when there are more tabs that way.
    overflow: bool = false,
    /// A cross on every tab. A press on it sets `closed`.
    closable: bool = false,
    /// Let tabs be dragged to another place. That sets `moved`.
    movable: bool = false,

    /// The tab whose cross was pressed. Remove it and set this to null.
    closed: ?usize = null,
    /// A tab was dragged over another. Apply it with `viewport.moveItem`
    /// and set this to null.
    moved: ?Move = null,
    dragging: ?usize = null,

    pub const Move = struct { from: usize, to: usize };

    const close_symbol = "×";

    /// Steps through the tabs that fit, left to right. `render` and the
    /// mouse both use it, so they agree.
    const Slots = struct {
        tabs: *const Tabs,
        area: Rect,
        x: u16,
        i: usize,
        first: bool = true,

        const Slot = struct { index: usize, rect: Rect, title: []const u8, badge: []const u8, divider_x: ?u16 };

        fn next(self: *Slots) ?Slot {
            const tabs = self.tabs;
            const end = self.area.right();
            if (self.i >= tabs.titles.len or self.x >= end) return null;

            var x = self.x;
            var divider_x: ?u16 = null;
            if (!self.first) {
                const w = text.width(tabs.divider);
                if (w > end - x) return null;
                divider_x = x;
                x += w;
            }
            const badge = if (self.i < tabs.badges.len) tabs.badges[self.i] else "";
            var extra = tabs.padding *| 2;
            if (badge.len > 0) extra +|= text.width(badge) +| 1;
            if (tabs.closable) extra +|= 2;

            const title = text.truncate(tabs.titles[self.i], end -| x -| extra);
            const cut = title.len < tabs.titles[self.i].len;
            const w = text.width(title) +| extra;
            if (w > end - x) return null;
            // With arrows to scroll by, half a title is no use.
            if (cut and tabs.overflow and !self.first) return null;
            defer {
                self.i += 1;
                self.x = x + w;
                self.first = false;
            }
            return .{ .index = self.i, .rect = .init(x, self.area.y, w, 1), .title = title, .badge = badge, .divider_x = divider_x };
        }
    };

    fn slots(self: *const Tabs, area: Rect) Slots {
        // Keep room for both arrows, so tabs stay put as they come and go.
        const inside: Rect = if (self.overflow and area.width > 4)
            .init(area.x + 1, area.y, area.width - 2, 1)
        else
            .init(area.x, area.y, area.width, @min(area.height, 1));
        return .{ .tabs = self, .area = inside, .x = inside.x, .i = @min(self.offset, self.titles.len -| 1) };
    }

    pub fn render(self: Tabs, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.titles.len == 0) return;
        var it = self.slots(area);
        var last: usize = 0;
        while (it.next()) |slot| {
            last = slot.index;
            if (slot.divider_x) |x| _ = buf.setString(x, area.y, self.divider, area.right() - x, self.style);
            const st = if (slot.index == self.selected) self.selected_style else self.style;
            // Pad with the tab's own style so the selection highlight
            // reads as a contiguous block.
            buf.fill(slot.rect, " ", st);
            const end = slot.rect.right();
            var x = buf.setString(slot.rect.x + self.padding, area.y, slot.title, end, st);
            if (slot.badge.len > 0) x = buf.setString(x + 1, area.y, slot.badge, end - x - 1, self.badge_style.over(st));
            if (self.closable) _ = buf.setString(x + 1, area.y, close_symbol, 1, st);
        }
        if (self.overflow and area.width > 4) {
            if (self.offset > 0) _ = buf.setString(area.x, area.y, "‹", 1, self.style);
            if (last + 1 < self.titles.len) _ = buf.setString(area.right() - 1, area.y, "›", 1, self.style);
        }
    }

    /// Adjusts `offset` so the selected tab is visible in `area`. Call it
    /// before rendering when `overflow` is on.
    pub fn scrollToSelected(self: *Tabs, area: Rect) void {
        if (self.titles.len == 0) return;
        const selected = @min(self.selected, self.titles.len - 1);
        if (selected < self.offset) self.offset = selected;
        while (self.offset < selected and !self.shows(selected, area)) self.offset += 1;
        // Do not leave room at the end while tabs are hidden at the start.
        while (self.offset > 0) {
            self.offset -= 1;
            if (self.shows(self.titles.len - 1, area)) continue;
            self.offset += 1;
            break;
        }
    }

    fn shows(self: *const Tabs, index: usize, area: Rect) bool {
        var it = self.slots(area);
        while (it.next()) |slot| if (slot.index == index) return true;
        return false;
    }

    /// Left and Right go to the next tab, and round at the ends. Home and
    /// End go to the first and last. Returns whether the key was consumed.
    pub fn handleKey(self: *Tabs, key: Key) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt or self.titles.len == 0) return false;
        switch (key.code) {
            .left => self.selectPrevious(),
            .right => self.selectNext(),
            .home => self.selected = 0,
            .end => self.selected = self.titles.len - 1,
            else => return false,
        }
        return true;
    }

    /// A left press selects the tab under it, and the wheel scrolls when
    /// `overflow` is on. Returns whether the event was consumed. `area` is
    /// the one passed to `render`.
    pub fn handleMouse(self: *Tabs, event: MouseEvent, area: Rect) bool {
        if (self.dragging != null and event.isLeft(.release)) {
            self.dragging = null;
            return true;
        }
        if (!area.contains(event.position()) or event.row != area.y or self.titles.len == 0) return false;

        if (self.overflow) {
            const arrows = event.isLeft(.press) and area.width > 4;
            if (event.action == .scroll_up or (arrows and event.col == area.x)) {
                self.offset -|= 1;
                return true;
            }
            if (event.action == .scroll_down or (arrows and event.col == area.right() - 1)) {
                if (!self.shows(self.titles.len - 1, area)) self.offset += 1;
                return true;
            }
        }

        const dragged = if (event.isLeft(.drag)) self.dragging orelse return false else null;
        if (dragged == null and !event.isLeft(.press)) return false;
        var it = self.slots(area);
        while (it.next()) |slot| {
            if (!slot.rect.contains(event.position())) continue;
            if (dragged) |from| {
                if (from != slot.index) {
                    self.moved = .{ .from = from, .to = slot.index };
                    self.dragging = slot.index;
                    self.selected = slot.index;
                }
                return true;
            }
            if (self.closable and event.col == slot.rect.right() - self.padding - 1) {
                self.closed = slot.index;
                return true;
            }
            self.selected = slot.index;
            if (self.movable) self.dragging = slot.index;
            return true;
        }
        return dragged != null;
    }

    /// Advances to the next tab, wrapping around to the first.
    pub fn selectNext(self: *Tabs) void {
        if (self.titles.len == 0) return;
        self.selected = if (self.selected +| 1 >= self.titles.len) 0 else self.selected + 1;
    }

    /// Steps back one tab, wrapping around to the last.
    pub fn selectPrevious(self: *Tabs) void {
        if (self.titles.len == 0) return;
        self.selected = if (self.selected == 0) self.titles.len - 1 else @min(self.selected, self.titles.len) - 1;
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
    tabs.selectPrevious();
    try std.testing.expectEqual(@as(usize, 2), tabs.selected);
    tabs.selectNext();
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

test "a click selects the tab drawn under it" {
    var tabs = Tabs{ .titles = &.{ "one", "two", "three" } };
    const area = Rect.init(1, 0, 14, 1); // " one │ two " and no room for " three "
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 16, 1));
    defer buf.deinit();

    var col: u16 = 0;
    while (col < 16) : (col += 1) {
        const before = tabs.selected;
        const hit = tabs.handleMouse(.{ .col = col, .row = 0, .button = .left, .action = .press }, area);
        if (!hit) {
            try std.testing.expectEqual(before, tabs.selected);
            continue;
        }
        // The clicked cell must be part of the highlighted tab.
        buf.reset();
        tabs.render(area, &buf);
        try std.testing.expect(buf.getCell(col, 0).style.mods.reverse);
    }
    try std.testing.expect(!tabs.handleMouse(.{ .col = 6, .row = 0, .button = .left, .action = .press }, area));
    try std.testing.expect(tabs.handleMouse(.{ .col = 8, .row = 0, .button = .left, .action = .press }, area));
    try std.testing.expectEqual(@as(usize, 1), tabs.selected);
}

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "overflowing tabs scroll to the selected one" {
    var tabs: Tabs = .{ .titles = &.{ "one", "two", "three", "four" }, .overflow = true };
    const area: Rect = .init(0, 0, 16, 1);
    try expectRender(testing.allocator, 16, 1, tabs, "  one │ two    ›");
    try testing.expect(tabs.handleKey(.{ .code = .end }));
    tabs.scrollToSelected(area);
    try expectRender(testing.allocator, 16, 1, tabs, "‹ three │ four ");
    tabs.selected = 0;
    tabs.scrollToSelected(area);
    try testing.expectEqual(0, tabs.offset);
    const right: MouseEvent = .{ .col = 15, .row = 0, .button = .left, .action = .press };
    for (0..9) |_| try testing.expect(tabs.handleMouse(right, area));
    try testing.expectEqual(2, tabs.offset);
}

test "badges, crosses and dragging" {
    var tabs: Tabs = .{ .titles = &.{ "in", "out" }, .badges = &.{"3"}, .closable = true, .movable = true };
    const area: Rect = .init(0, 0, 20, 1);
    try expectRender(testing.allocator, 20, 1, tabs, " in 3 × │ out ×");
    var event: MouseEvent = .{ .col = 14, .row = 0, .button = .left, .action = .press };
    try testing.expect(tabs.handleMouse(event, area));
    try testing.expectEqual(1, tabs.closed);
    try testing.expectEqual(0, tabs.selected);

    event.col = 10;
    _ = tabs.handleMouse(event, area);
    try testing.expectEqual(1, tabs.selected);
    event = .{ .col = 2, .row = 0, .button = .left, .action = .drag };
    try testing.expect(tabs.handleMouse(event, area));
    try testing.expectEqual(Tabs.Move{ .from = 1, .to = 0 }, tabs.moved.?);
    event.action = .release;
    try testing.expect(tabs.handleMouse(event, area));
    event.action = .drag;
    try testing.expect(!tabs.handleMouse(event, area));
}
