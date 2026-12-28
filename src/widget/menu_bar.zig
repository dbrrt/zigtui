//! `MenuBar`: the menus of an app along the top of the screen.
//!
//! Draw the bar with `render`, and call `renderPopup` after the rest of the
//! frame.

const context_menu = @import("context_menu.zig");
const ContextMenu = context_menu.ContextMenu;
const MenuItem = context_menu.MenuItem;
const parseChord = @import("../keymap.zig").parseChord;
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

pub const Menu = struct { label: []const u8, items: []const MenuItem };

pub const MenuBar = struct {
    menus: []const Menu,
    selected: usize = 0,
    /// The menu that is open, and how menus look.
    popup: ContextMenu = .{},
    chosen: ?usize = null,
    style: Style = Style.default.withReverse(),
    active_style: Style = Style.default.withBold(),

    pub fn isOpen(self: *const MenuBar) bool {
        return self.popup.is_open;
    }

    /// The `id` of the item that was chosen, once.
    pub fn takeChosen(self: *MenuBar) ?usize {
        if (self.popup.takeChosen()) |id| return id;
        defer self.chosen = null;
        return self.chosen;
    }

    fn labelArea(self: *const MenuBar, index: usize, area: Rect) Rect {
        var x = area.x;
        for (self.menus[0..index]) |menu| x +|= text.width(menu.label) +| 2;
        return area.intersection(.init(x, area.y, text.width(self.menus[index].label) +| 2, 1));
    }

    /// Opens a menu. `area` is the one of the bar.
    pub fn open(self: *MenuBar, index: usize, area: Rect) void {
        if (index >= self.menus.len) return;
        self.selected = index;
        self.popup.items = self.menus[index].items;
        self.popup.openAt(self.labelArea(index, area));
    }

    /// F10 opens the first menu, and Alt with a letter the one that starts
    /// with it. Left and Right go to the next menu. While all are closed, the
    /// keys shown in the menus work. Returns whether the key was consumed.
    pub fn handleKey(self: *MenuBar, key: Key, area: Rect) bool {
        if (self.menus.len == 0) return false;
        if (self.popup.is_open) {
            if (self.popup.handleKey(key)) return true;
            const n = self.menus.len;
            const from = @min(self.selected, n - 1);
            self.open(if (key.is(.left)) (from + n - 1) % n else (from + 1) % n, area);
            _ = self.popup.handleKey(.{ .code = .down });
            return true;
        }
        for (self.menus) |menu| if (find(menu.items, key)) |id| {
            self.chosen = id;
            return true;
        };
        const index = if (key.code == .f and key.code.f == 10) 0 else if (key.mods.alt and key.code == .char) for (self.menus, 0..) |menu, i| {
            const c = key.code.char;
            if (menu.label.len > 0 and c < 0x80 and std.ascii.toLower(menu.label[0]) == std.ascii.toLower(@intCast(c))) break i;
        } else return false else return false;
        self.open(index, area);
        _ = self.popup.handleKey(.{ .code = .down });
        return true;
    }

    fn find(items: []const MenuItem, key: Key) ?usize {
        for (items) |item| {
            if (item.disabled) continue;
            if (find(item.items, key)) |id| return id;
            if (item.key.len == 0) continue;
            if (std.meta.eql(parseChord(item.key), key)) return item.id;
        }
        return null;
    }

    /// `area` is the one of the bar, and `screen` where menus may go.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *MenuBar, event: MouseEvent, area: Rect, screen: Rect) bool {
        for (0..self.menus.len) |i| {
            if (!self.labelArea(i, area).contains(event.position())) continue;
            if (event.isLeft(.press)) {
                if (self.popup.is_open and self.selected == i) self.popup.close() else self.open(i, area);
                return true;
            }
            // With one open, the pointer goes through all.
            if (self.popup.is_open and event.action == .move and self.selected != i) self.open(i, area);
            return self.popup.is_open;
        }
        return self.popup.handleMouse(event, screen);
    }

    pub fn render(self: MenuBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(.init(area.x, area.y, area.width, 1), " ", self.style);
        for (self.menus, 0..) |menu, i| {
            const at = self.labelArea(i, area);
            if (at.isEmpty()) break;
            const st = if (self.popup.is_open and i == self.selected) self.active_style else self.style;
            buf.fill(at, " ", st);
            if (at.width > 1) (Content{ .text = menu.label }).draw(.init(at.x + 1, at.y, at.width - 1, 1), buf, st, .left, "");
        }
    }

    pub fn renderPopup(self: MenuBar, screen: Rect, buf: *Buffer) void {
        self.popup.render(screen, buf);
    }
};

test "menus open, change and choose" {
    const testing = std.testing;
    var bar: MenuBar = .{ .menus = &.{
        .{ .label = "File", .items = &.{ .{ .label = "Save", .id = 1, .key = "ctrl+s" }, .{ .label = "Quit", .id = 2 } } },
        .{ .label = "Edit", .items = &.{.{ .label = "Undo", .id = 3 }} },
    } };
    const area: Rect = .init(0, 0, 20, 1);
    const screen: Rect = .init(0, 0, 20, 6);
    try testing.expect(bar.handleKey(.{ .code = .{ .char = 's' }, .mods = .{ .ctrl = true } }, area));
    try testing.expectEqual(1, bar.takeChosen());
    try testing.expect(!bar.handleKey(.{ .code = .{ .char = 'e' } }, area));
    try testing.expect(bar.handleKey(.{ .code = .{ .char = 'e' }, .mods = .{ .alt = true } }, area));
    try testing.expect(bar.handleKey(.{ .code = .right }, area));
    try testing.expectEqual(0, bar.selected);
    _ = bar.handleKey(.{ .code = .down }, area);
    _ = bar.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(2, bar.takeChosen());
    try testing.expect(bar.handleMouse(.{ .col = 1, .row = 0, .button = .left, .action = .press }, area, screen));
    try testing.expect(bar.handleMouse(.{ .col = 8, .row = 0, .button = .none, .action = .move }, area, screen));
    var buf = try Buffer.init(testing.allocator, screen);
    defer buf.deinit();
    bar.render(area, &buf);
    bar.renderPopup(screen, &buf);
    try testing.expectEqualStrings("F", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings("U", buf.getCell(8, 2).bytes());
    try testing.expect(!buf.getCell(7, 0).style.mods.reverse);
}
