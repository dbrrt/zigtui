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
const Key = event_mod.Key;
const Rect = geometry.Rect;
const Style = style_mod.Style;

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

    pub fn toggleAt(self: *MultiSelect, i: usize) void {
        if (i < self.checked.len) self.checked[i] = !self.checked[i];
    }

    pub fn toggleCursor(self: *MultiSelect) void {
        self.toggleAt(self.cursor);
    }

    pub fn setAll(self: *MultiSelect, value: bool) void {
        for (self.checked, 0..) |*flag, i| {
            if (i < self.options.len) flag.* = value;
        }
    }

    pub fn moveDown(self: *MultiSelect) void {
        if (self.options.len == 0) return;
        self.cursor = @min(self.cursor + 1, self.options.len - 1);
    }

    pub fn moveUp(self: *MultiSelect) void {
        self.cursor -|= 1;
    }

    /// Up/Down move, Space toggles, `a` checks all and `n` clears all.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *MultiSelect, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.up)) {
            self.moveUp();
            return true;
        }
        if (key.is(.down)) {
            self.moveDown();
            return true;
        }
        if (key.matches(' ', .{})) {
            self.toggleCursor();
            return true;
        }
        if (key.matches('a', .{})) {
            self.setAll(true);
            return true;
        }
        if (key.matches('n', .{})) {
            self.setAll(false);
            return true;
        }
        return false;
    }

    pub fn scrollToCursor(self: *MultiSelect, height: u16) void {
        if (height == 0) return;
        if (self.cursor < self.offset) {
            self.offset = self.cursor;
        } else if (self.cursor >= self.offset + height) {
            self.offset = self.cursor - height + 1;
        }
    }

    pub fn render(self: MultiSelect, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        var y = area.y;
        var i = self.offset;
        while (i < self.options.len and y < area.bottom()) : ({
            i += 1;
            y += 1;
        }) {
            // The cursor is only highlighted while the widget has focus,
            // so an inactive list does not look active.
            const on_cursor = self.focused and i == self.cursor;
            const st = if (on_cursor) self.cursor_style else self.style;
            if (on_cursor) buf.fill(.init(area.x, y, area.width, 1), " ", st);

            const symbol = if (self.isChecked(i)) self.checked_symbol else self.unchecked_symbol;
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
