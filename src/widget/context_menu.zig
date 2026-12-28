//! `ContextMenu`: a menu at the pointer or next to something, with menus
//! inside it.
//!
//! ```zig
//! .mouse => |m| if (m.button == .right) self.menu.openAt(.init(m.col, m.row, 1, 1)),
//! if (self.menu.takeChosen()) |id| switch (@as(Action, @enumFromInt(id))) { ... }
//! self.menu.render(frame.area, frame.buffer);   // after the rest of the frame
//! ```

const block = @import("block.zig");
const placeBeside = @import("popover.zig").placeBeside;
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

pub const MenuItem = struct {
    label: []const u8,
    /// What `takeChosen` returns, such as the number of an enum value.
    id: usize = 0,
    /// The key that does the same, shown at the right. `MenuBar` also reacts
    /// to it.
    key: []const u8 = "",
    disabled: bool = false,
    /// Shows whether something is on.
    checked: ?bool = null,
    /// Opens another menu instead of being chosen.
    items: []const MenuItem = &.{},
    is_separator: bool = false,

    pub const separator: MenuItem = .{ .label = "", .is_separator = true };

    fn canSelect(self: MenuItem) bool {
        return !self.disabled and !self.is_separator;
    }
};

pub const ContextMenu = struct {
    items: []const MenuItem = &.{},
    anchor: Rect = .{},
    is_open: bool = false,
    /// The selected item of each menu that is open.
    path: [max_depth]?usize = @splat(null),
    /// How many menus are open inside the first one.
    depth: usize = 0,
    chosen: ?usize = null,
    borders: block.BorderSet = .rounded,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    key_style: Style = Style.default.withDim(),

    /// Menus inside each other. Deeper ones do not open.
    pub const max_depth = 6;

    /// Opens below `anchor`, or above it where there is more room.
    pub fn openAt(self: *ContextMenu, anchor: Rect) void {
        self.anchor = anchor;
        self.is_open = true;
        self.depth = 0;
        self.path = @splat(null);
        self.chosen = null;
    }

    pub fn close(self: *ContextMenu) void {
        self.is_open = false;
    }

    /// The `id` of the item that was chosen, once.
    pub fn takeChosen(self: *ContextMenu) ?usize {
        defer self.chosen = null;
        return self.chosen;
    }

    fn itemsAt(self: *const ContextMenu, level: usize) []const MenuItem {
        var items = self.items;
        for (0..level) |l| {
            const i = self.path[l] orelse return &.{};
            if (i >= items.len) return &.{};
            items = items[i].items;
        }
        return items;
    }

    fn levelArea(self: *const ContextMenu, level: usize, screen: Rect) Rect {
        var anchor = self.anchor;
        var area: Rect = .{};
        for (0..level + 1) |l| {
            const items = self.itemsAt(l);
            area = placeBeside(anchor, screen, sizeOf(items), if (l == 0) .below else .right, .left);
            // The first item of the next one is beside the one it belongs to.
            const row = (self.path[l] orelse 0) -| self.firstItem(l, area);
            anchor = .init(area.x, area.y +| std.math.lossyCast(u16, row), area.width, 1);
        }
        return area;
    }

    fn sizeOf(items: []const MenuItem) geometry.Size {
        var label: u16 = 0;
        var key: u16 = 0;
        var checks: u16 = 0;
        for (items) |item| {
            label = @max(label, text.width(item.label));
            key = @max(key, if (item.items.len > 0) 1 else text.width(item.key));
            if (item.checked != null) checks = 2;
        }
        return .{
            .width = label +| checks +| 4 +| if (key > 0) key +| 2 else 0,
            .height = std.math.lossyCast(u16, items.len +| 2),
        };
    }

    /// The first item shown when not all fit.
    fn firstItem(self: *const ContextMenu, level: usize, area: Rect) usize {
        const height = area.height -| 2;
        return @min((self.path[level] orelse 0) +| 1 -| height, self.itemsAt(level).len);
    }

    fn step(self: *ContextMenu, level: usize, from: ?usize, down: bool) void {
        const items = self.itemsAt(level);
        var i = from orelse if (down) items.len -| 1 else 0;
        for (items) |_| {
            i = (i % items.len + if (down) 1 else items.len - 1) % items.len;
            if (!items[i].canSelect()) continue;
            self.path[level] = i;
            return;
        }
    }

    fn openInner(self: *ContextMenu) bool {
        const items = self.itemsAt(self.depth);
        const i = self.path[self.depth] orelse return false;
        if (i >= items.len or items[i].items.len == 0 or self.depth + 1 == max_depth) return false;
        self.depth += 1;
        self.path[self.depth] = null;
        return true;
    }

    fn choose(self: *ContextMenu) void {
        const items = self.itemsAt(self.depth);
        const i = self.path[self.depth] orelse return;
        if (i >= items.len or !items[i].canSelect()) return;
        if (items[i].items.len > 0) {
            if (self.openInner()) self.step(self.depth, null, true);
            return;
        }
        self.chosen = items[i].id;
        self.close();
    }

    /// Up and Down move, Right and Left go into and out of a menu, Enter
    /// chooses, Escape goes back, and a letter goes to the next item that
    /// starts with it. Returns whether the key was consumed, which is false
    /// for Left and Right when there is nowhere to go.
    pub fn handleKey(self: *ContextMenu, key: Key) bool {
        if (!self.is_open) return false;
        const at = self.path[self.depth];
        switch (key.code) {
            .up => self.step(self.depth, at, false),
            .down => self.step(self.depth, at, true),
            .home => self.step(self.depth, null, true),
            .end => self.step(self.depth, null, false),
            .right => {
                if (!self.openInner()) return false;
                self.step(self.depth, null, true);
            },
            .left => {
                if (self.depth == 0) return false;
                self.depth -= 1;
            },
            .escape => if (self.depth == 0) self.close() else {
                self.depth -= 1;
            },
            .enter => self.choose(),
            .char => |c| {
                if (c == ' ') {
                    self.choose();
                    return true;
                }
                const items = self.itemsAt(self.depth);
                for (1..items.len + 1) |k| {
                    const i = ((at orelse items.len - 1) % items.len + k) % items.len;
                    if (!items[i].canSelect() or items[i].label.len == 0) continue;
                    if (c < 0x80 and std.ascii.toLower(items[i].label[0]) == std.ascii.toLower(@intCast(c))) {
                        self.path[self.depth] = i;
                        break;
                    }
                }
            },
            else => {},
        }
        return true;
    }

    /// The pointer selects and opens what is inside, a left press chooses,
    /// and one elsewhere closes the menu. `screen` is the area given to
    /// `render`. Returns whether the event was consumed.
    pub fn handleMouse(self: *ContextMenu, event: MouseEvent, screen: Rect) bool {
        if (!self.is_open) return false;
        const pressed = event.action == .press;
        var level = self.depth + 1;
        while (level > 0) {
            level -= 1;
            const area = self.levelArea(level, screen);
            if (!area.contains(event.position())) continue;
            if (event.row == area.y or event.row + 1 >= area.bottom()) return true;
            if (!pressed and event.action != .move and event.action != .drag) return true;
            const i = self.firstItem(level, area) + event.row - area.y - 1;
            const items = self.itemsAt(level);
            if (i >= items.len or !items[i].canSelect()) return true;
            // What is open stays while the pointer is on its item.
            if (self.path[level] != i or level == self.depth) {
                self.depth = level;
                self.path[level] = i;
                if (!self.openInner() and event.isLeft(.press)) self.choose();
            }
            return true;
        }
        if (pressed) self.close();
        return pressed;
    }

    pub fn render(self: ContextMenu, screen: Rect, buf: *Buffer) void {
        if (!self.is_open) return;
        for (0..self.depth + 1) |level| {
            const area = self.levelArea(level, screen);
            if (area.width < 3 or area.height < 3) return;
            buf.fill(area, " ", self.style);
            (block.Block{ .borders = self.borders, .style = self.border_style.over(self.style) }).render(area, buf);
            const items = self.itemsAt(level);
            const first = self.firstItem(level, area);
            for (items[first..@min(first + area.height - 2, items.len)], first..) |item, i| {
                const row: Rect = .init(area.x + 1, area.y + 1 + @as(u16, @intCast(i - first)), area.width - 2, 1);
                self.renderItem(item, self.path[level] == i, hasChecks(items), row, buf);
            }
        }
    }

    fn hasChecks(items: []const MenuItem) bool {
        for (items) |item| if (item.checked != null) return true;
        return false;
    }

    fn renderItem(self: ContextMenu, item: MenuItem, here: bool, checks: bool, row: Rect, buf: *Buffer) void {
        if (item.is_separator) return buf.fill(row, "─", self.border_style.over(self.style));
        const base = if (item.disabled) self.disabled_style.over(self.style) else self.style;
        const st = if (here) self.selected_style.over(base) else base;
        if (here) buf.fill(row, " ", st);
        const inside: Rect = .init(row.x + 1, row.y, row.width -| 2, 1);
        var label = inside;
        if (checks and inside.width > 2) {
            if (item.checked orelse false) _ = buf.setString(inside.x, row.y, "✓", 1, st);
            label = .init(inside.x + 2, row.y, inside.width - 2, 1);
        }
        (Content{ .text = item.label }).draw(label, buf, st, .left, "…");
        const at_right = if (item.items.len > 0) "›" else item.key;
        if (text.width(item.label) + text.width(at_right) < label.width)
            (Content{ .text = at_right }).draw(inside, buf, if (here) st else self.key_style.over(base), .right, "");
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample = [_]MenuItem{
    .{ .label = "Cut", .id = 1, .key = "ctrl+x" },
    .{ .label = "Copy", .id = 2, .disabled = true },
    .separator,
    .{ .label = "Sort by", .items = &.{ .{ .label = "Name", .id = 4, .checked = true }, .{ .label = "Size", .id = 5, .checked = false } } },
};

test "menus open inside menus, by key" {
    var menu: ContextMenu = .{ .items = &sample };
    try testing.expect(!menu.handleKey(.{ .code = .down }));
    menu.openAt(.init(1, 0, 1, 1));
    for ([_]Key.Code{ .down, .down, .right, .down }) |code| try testing.expect(menu.handleKey(.{ .code = code }));
    try expectRender(testing.allocator, 32, 8, menu,
        \\
        \\ ╭─────────────────╮
        \\ │ Cut      ctrl+x │
        \\ │ Copy            │
        \\ │─────────────────│╭────────╮
        \\ │ Sort by       › ││ ✓ Name │
        \\ ╰─────────────────╯│   Size │
        \\                    ╰────────╯
    );
    try testing.expect(menu.handleKey(.{ .code = .enter }));
    try testing.expectEqual(5, menu.takeChosen());
    try testing.expectEqual(null, menu.takeChosen());
    try testing.expect(!menu.is_open);
}

test "menus work with the pointer and on any screen" {
    var menu: ContextMenu = .{ .items = &sample };
    const screen: Rect = .init(0, 0, 40, 12);
    menu.openAt(.init(0, 0, 1, 1));
    try testing.expect(menu.handleMouse(.{ .col = 3, .row = 5, .button = .none, .action = .move }, screen));
    try testing.expectEqual(1, menu.depth);
    const inner = menu.levelArea(1, screen);
    try testing.expect(menu.handleMouse(.{ .col = inner.x + 2, .row = inner.y + 1, .button = .left, .action = .press }, screen));
    try testing.expectEqual(4, menu.takeChosen());
    menu.openAt(.init(0, 0, 1, 1));
    try testing.expect(menu.handleMouse(.{ .col = 39, .row = 11, .button = .left, .action = .press }, screen));
    try testing.expect(!menu.is_open);
    for (0..24) |w| for (0..8) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        menu.openAt(.init(@intCast(w / 2), @intCast(h / 2), 1, 1));
        menu.path[0] = 3;
        menu.depth = h % 2;
        menu.render(buf.area, &buf);
    };
}
