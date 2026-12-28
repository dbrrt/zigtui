//! `MultiSelect`: a scrolling list where any number of rows can be
//! checked. Unlike a column of `Checkbox`es it has one moving cursor,
//! which is what you want once the list is longer than a few rows.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Filter = @import("../filter.zig").Filter;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
const Viewport = @import("../viewport.zig").Viewport;

pub const MultiSelect = struct {
    options: []const []const u8,
    /// One flag per option, owned by the caller. Entries past the end of
    /// `options` are ignored; a short slice simply limits what can be
    /// checked.
    checked: []bool,
    cursor: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    style: Style = .{},
    cursor_style: Style = Style.default.withReverse(),
    checked_symbol: []const u8 = "[x] ",
    unchecked_symbol: []const u8 = "[ ] ",
    /// The most that can be checked, or null for no limit. The others look
    /// disabled once it is reached.
    max_checked: ?usize = null,
    disabled_style: Style = Style.default.withDim(),
    /// `/` searches.
    searchable: bool = false,
    searching: bool = false,
    filter: Filter = .{},
    placeholder_style: Style = Style.default.withDim(),
    /// The option last toggled, where a range starts.
    anchor: ?usize = null,
    /// Rows Page Up and Page Down move by. `scrollToCursor` keeps it at
    /// the height of the list.
    page: u16 = 10,

    pub fn isChecked(self: MultiSelect, i: usize) bool {
        return i < self.checked.len and self.checked[i];
    }

    pub fn countChecked(self: MultiSelect) usize {
        var n: usize = 0;
        for (self.checked, 0..) |flag, i| {
            if (flag and i < self.options.len) n += 1;
        }
        return n;
    }

    /// Whether one more can be checked.
    fn hasRoom(self: MultiSelect) bool {
        return self.countChecked() < self.max_checked orelse return true;
    }

    fn setAt(self: *MultiSelect, i: usize, value: bool) void {
        if (i >= self.checked.len or i >= self.options.len) return;
        if (value and !self.checked[i] and !self.hasRoom()) return;
        self.checked[i] = value;
    }

    /// Checks or unchecks an option. Does nothing when `max_checked` are
    /// checked already.
    pub fn toggle(self: *MultiSelect, i: usize) void {
        if (i < self.checked.len) self.setAt(i, !self.checked[i]);
        self.anchor = i;
    }

    pub fn toggleCursor(self: *MultiSelect) void {
        if (self.shows(self.cursor)) self.toggle(self.cursor);
    }

    /// Checks or unchecks all options that match the filter.
    pub fn setAll(self: *MultiSelect, value: bool) void {
        for (0..self.options.len) |i| {
            if (self.shows(i)) self.setAt(i, value);
        }
    }

    /// Gives every option from the last one toggled to `to` its state.
    fn setRange(self: *MultiSelect, to: usize) void {
        const from = @min(self.anchor orelse self.cursor, self.options.len -| 1);
        const value = self.isChecked(from);
        for (@min(from, to)..@max(from, to) + 1) |i| {
            if (self.shows(i)) self.setAt(i, value);
        }
    }

    fn shows(self: *const MultiSelect, i: usize) bool {
        return i < self.options.len and self.filter.matches(self.options[i]);
    }

    /// How many of the options before `end` match the filter.
    fn countShown(self: *const MultiSelect, end: usize) usize {
        if (self.filter.len == 0) return @min(end, self.options.len);
        var n: usize = 0;
        for (0..@min(end, self.options.len)) |i| n += @intFromBool(self.shows(i));
        return n;
    }

    /// The option on row `row` of the matches.
    fn shownAt(self: *const MultiSelect, row: usize) ?usize {
        if (self.filter.len == 0) return if (row < self.options.len) row else null;
        var left = row;
        for (0..self.options.len) |i| {
            if (!self.shows(i)) continue;
            if (left == 0) return i;
            left -= 1;
        }
        return null;
    }

    fn move(self: *MultiSelect, by: Viewport.Move) void {
        const view: Viewport = .{ .total = self.countShown(self.options.len), .height = self.page };
        self.cursor = self.shownAt(view.moved(self.countShown(self.cursor), by)) orelse self.cursor;
    }

    pub fn moveDown(self: *MultiSelect) void {
        self.move(.down);
    }

    pub fn moveUp(self: *MultiSelect) void {
        self.move(.up);
    }

    /// Up/Down, paging, Home and End move, and with Shift check what they
    /// pass over. Space toggles, `a` checks all and `n` clears all. With
    /// `searchable`, `/` starts a search, Enter ends it, and Escape drops
    /// it. Returns whether the key was consumed.
    pub fn handleKey(self: *MultiSelect, key: Key) bool {
        if (!self.focused) return false;
        if (self.searching) {
            if (key.is(.escape)) self.filter.clear();
            if (key.is(.escape) or key.is(.enter)) {
                self.searching = false;
                return true;
            }
            if (self.filter.handleKey(key)) {
                if (!self.shows(self.cursor)) self.cursor = self.shownAt(0) orelse self.cursor;
                return true;
            }
        }
        if (Viewport.Move.fromKey(key)) |by| {
            const from = self.cursor;
            self.move(by);
            if (key.mods.shift) {
                for (0..self.options.len) |i| {
                    if (i < @min(from, self.cursor) or i > @max(from, self.cursor)) continue;
                    if (self.shows(i)) self.setAt(i, true);
                }
            }
            return true;
        }
        if (key.matches(' ', .{})) {
            self.toggleCursor();
        } else if (key.matches('a', .{})) {
            self.setAll(true);
        } else if (key.matches('n', .{})) {
            self.setAll(false);
        } else if (self.searchable and key.matches('/', .{})) {
            self.searching = true;
        } else if (self.filter.len > 0 and key.is(.escape)) {
            self.filter.clear();
        } else return false;
        return true;
    }

    /// A left press toggles the option under it, and with Shift the range
    /// from the last one. The wheel scrolls. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *MultiSelect, event: MouseEvent, area: Rect) bool {
        const list = self.listArea(area);
        if (!list.contains(event.position())) return false;
        const view: Viewport = .{ .total = self.countShown(self.options.len), .height = list.height, .offset = self.offset };
        if (event.scrolled(self.offset, view.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = view.rowAt(list, event.position()) orelse return false;
        const option = self.shownAt(row) orelse return false;
        self.cursor = option;
        if (event.mods.shift) self.setRange(option) else self.toggle(option);
        return true;
    }

    /// The rows for options, under the search line if there is one.
    fn listArea(self: MultiSelect, area: Rect) Rect {
        if (!self.showsSearch() or area.height < 2) return area;
        return .init(area.x, area.y + 1, area.width, area.height - 1);
    }

    fn showsSearch(self: MultiSelect) bool {
        return self.searching or self.filter.len > 0;
    }

    /// `height` is that of the area passed to `render`.
    pub fn scrollToCursor(self: *MultiSelect, height: u16) void {
        const rows = self.listArea(.init(0, 0, 1, height)).height;
        self.page = @max(rows, 1);
        const view: Viewport = .{ .total = self.countShown(self.options.len), .height = rows, .offset = self.offset };
        // A search may have left fewer rows than the offset.
        self.offset = @min(view.reveal(self.countShown(self.cursor)), view.maxOffset());
    }

    pub fn render(self: MultiSelect, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const list = self.listArea(area);
        if (list.y > area.y) {
            const x = buf.setString(area.x, area.y, "/", area.width, self.placeholder_style);
            _ = buf.setString(x, area.y, self.filter.text(), area.right() - x, self.style);
        }

        const full = !self.hasRoom();
        var y = list.y;
        var i = self.shownAt(self.offset) orelse return;
        while (i < self.options.len and y < list.bottom()) : (i += 1) {
            if (!self.shows(i)) continue;
            defer y += 1;
            // The cursor is only highlighted while the widget has focus,
            // so an inactive list does not look active.
            const on_cursor = self.focused and i == self.cursor;
            const checked = self.isChecked(i);
            const st = if (on_cursor) self.cursor_style else if (full and !checked) self.disabled_style else self.style;
            if (on_cursor) buf.fill(.init(area.x, y, area.width, 1), " ", st);

            const symbol = if (checked) self.checked_symbol else self.unchecked_symbol;
            const x = buf.setString(area.x, y, symbol, area.width, st);
            const left = area.right() -| x;
            _ = buf.setString(x, y, text.truncate(self.options[i], left), left, st);
        }
    }
};

const testing = std.testing;

test "space toggles the option under the cursor" {
    var flags = [_]bool{ false, false, false };
    var ms = MultiSelect{
        .options = &.{ "a", "b", "c" },
        .checked = &flags,
        .focused = true,
    };

    _ = ms.handleKey(.{ .code = .down });
    _ = ms.handleKey(.{ .code = .{ .char = ' ' } });
    try testing.expect(!flags[0]);
    try testing.expect(flags[1]);
    try testing.expectEqual(@as(usize, 1), ms.countChecked());
}

test "a and n check and clear everything" {
    var flags = [_]bool{ false, false };
    var ms = MultiSelect{ .options = &.{ "a", "b" }, .checked = &flags, .focused = true };

    _ = ms.handleKey(.{ .code = .{ .char = 'a' } });
    try testing.expectEqual(@as(usize, 2), ms.countChecked());
    _ = ms.handleKey(.{ .code = .{ .char = 'n' } });
    try testing.expectEqual(@as(usize, 0), ms.countChecked());
}

test "the cursor clamps at both ends" {
    var flags = [_]bool{ false, false };
    var ms = MultiSelect{ .options = &.{ "a", "b" }, .checked = &flags, .focused = true };

    _ = ms.handleKey(.{ .code = .up });
    try testing.expectEqual(@as(usize, 0), ms.cursor);
    _ = ms.handleKey(.{ .code = .down });
    _ = ms.handleKey(.{ .code = .down });
    try testing.expectEqual(@as(usize, 1), ms.cursor);
}

test "checked rows show their marker" {
    var flags = [_]bool{ true, false };
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 2));
    defer buf.deinit();

    (MultiSelect{ .options = &.{ "on", "off" }, .checked = &flags }).render(buf.area, &buf);

    try testing.expectEqualStrings("x", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(1, 1).bytes());
    try testing.expectEqualStrings("o", buf.getCell(4, 0).bytes());
}

test "the cursor highlight only shows while focused" {
    var flags = [_]bool{ false, false };
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 2));
    defer buf.deinit();

    var ms = MultiSelect{ .options = &.{ "a", "b" }, .checked = &flags };
    ms.render(buf.area, &buf);
    try testing.expect(!buf.getCell(0, 0).style.mods.reverse);

    ms.focused = true;
    buf.reset();
    ms.render(buf.area, &buf);
    try testing.expect(buf.getCell(0, 0).style.mods.reverse);
}

test "scrolling keeps the cursor visible" {
    var flags = [_]bool{ false, false, false, false };
    var ms = MultiSelect{
        .options = &.{ "a", "b", "c", "d" },
        .checked = &flags,
        .cursor = 3,
    };
    ms.scrollToCursor(2);
    try testing.expectEqual(@as(usize, 2), ms.offset);
}

test "a shorter flags slice limits what can be checked" {
    var flags = [_]bool{false};
    var ms = MultiSelect{ .options = &.{ "a", "b" }, .checked = &flags, .focused = true };

    ms.cursor = 1;
    ms.toggleCursor(); // out of range for `checked`
    try testing.expectEqual(@as(usize, 0), ms.countChecked());
    try testing.expect(!ms.isChecked(1));
}

const expectRender = @import("../testing.zig").expectRender;

test "ranges and limits" {
    var flags: [6]bool = @splat(false);
    var list: MultiSelect = .{ .options = &.{ "a", "b", "c", "d", "e", "f" }, .checked = &flags, .focused = true, .max_checked = 4 };
    _ = list.handleKey(.{ .code = .down, .mods = .{ .shift = true } });
    try testing.expectEqualSlices(bool, &.{ true, true, false, false, false, false }, &flags);
    const area: Rect = .init(0, 0, 8, 6);
    var press: MouseEvent = .{ .col = 0, .row = 2, .button = .left, .action = .press };
    _ = list.handleMouse(press, area);
    press.row = 5;
    press.mods.shift = true;
    _ = list.handleMouse(press, area);
    // Only four fit.
    try testing.expectEqualSlices(bool, &.{ true, true, true, true, false, false }, &flags);
    list.toggle(5);
    try testing.expect(!flags[5]);
    list.setAll(false);
    try testing.expectEqual(0, list.countChecked());
}

test "searching limits what is shown and what is checked" {
    var flags: [4]bool = @splat(false);
    var list: MultiSelect = .{ .options = &.{ "Ramen", "Pasta", "Pho", "Tea" }, .checked = &flags, .focused = true, .searchable = true };
    for ("/p") |c| try testing.expect(list.handleKey(.{ .code = .{ .char = c } }));
    list.scrollToCursor(4);
    try expectRender(testing.allocator, 10, 4, list, "/p\n[ ] Pasta\n[ ] Pho");
    try testing.expectEqual(1, list.cursor);
    _ = list.handleKey(.{ .code = .enter });
    _ = list.handleKey(.{ .code = .{ .char = 'a' } });
    try testing.expectEqualSlices(bool, &.{ false, true, true, false }, &flags);
    _ = list.handleKey(.{ .code = .down });
    try testing.expectEqual(2, list.cursor);
    try testing.expect(list.handleKey(.{ .code = .escape }));
    try testing.expect(!list.handleKey(.{ .code = .escape }));
    try expectRender(testing.allocator, 10, 1, list, "[ ] Ramen");
}
