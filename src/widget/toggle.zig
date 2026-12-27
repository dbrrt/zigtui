//! `Checkbox` and `RadioGroup`: simple boolean and single-choice inputs.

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

pub const Checkbox = struct {
    label: []const u8 = "",
    checked: bool = false,
    /// Neither on nor off, for a box that stands for several others.
    /// Toggling it checks it.
    mixed: bool = false,
    disabled: bool = false,
    /// Draws the focus marker; drive this from your own focus handling.
    focused: bool = false,
    style: Style = .{},
    checked_style: Style = .{},
    disabled_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    checked_symbol: []const u8 = "[x] ",
    mixed_symbol: []const u8 = "[-] ",
    unchecked_symbol: []const u8 = "[ ] ",

    pub fn toggle(self: *Checkbox) void {
        self.checked = self.mixed or !self.checked;
        self.mixed = false;
    }

    /// Space and Enter toggle a focused checkbox. Returns whether the
    /// key was consumed, matching the other input widgets.
    pub fn handleKey(self: *Checkbox, key: Key) bool {
        if (!self.focused or self.disabled) return false;
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle();
            return true;
        }
        return false;
    }

    /// A left press on the box or its label toggles. Returns whether the
    /// event was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Checkbox, event: MouseEvent, area: Rect) bool {
        const target: Rect = .init(area.x, area.y, @min(self.width(), area.width), @min(1, area.height));
        if (self.disabled or !event.isLeft(.press) or !target.contains(event.position())) return false;
        self.toggle();
        return true;
    }

    fn symbolOf(self: Checkbox) []const u8 {
        return if (self.mixed) self.mixed_symbol else if (self.checked) self.checked_symbol else self.unchecked_symbol;
    }

    pub fn render(self: Checkbox, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = if (self.disabled)
            self.disabled_style
        else if (self.focused)
            self.focused_style
        else if (self.checked or self.mixed)
            self.checked_style
        else
            self.style;

        if (self.focused) buf.fill(.init(area.x, area.y, area.width, 1), " ", st);

        const x = buf.setString(area.x, area.y, self.symbolOf(), area.width, st);
        const left = area.right() -| x;
        _ = buf.setString(x, area.y, text.truncate(self.label, left), left, st);
    }

    /// Width needed to render the checkbox and its label.
    pub fn width(self: Checkbox) u16 {
        return text.width(self.symbolOf()) + text.width(self.label);
    }
};

pub const RadioGroup = struct {
    options: []const []const u8,
    selected: usize = 0,
    /// Options that cannot be chosen, one flag per option.
    disabled: []const bool = &.{},
    style: Style = .{},
    selected_style: Style = .{},
    disabled_style: Style = Style.default.withDim(),
    /// Highlights the whole selected row; useful when the group has focus.
    focused: bool = false,
    focused_style: Style = Style.default.withReverse(),
    selected_symbol: []const u8 = "(•) ",
    unselected_symbol: []const u8 = "( ) ",
    direction: enum { vertical, horizontal } = .vertical,
    /// Cells between options when horizontal.
    spacing: u16 = 2,

    pub fn selectNext(self: *RadioGroup) void {
        self.step(1);
    }

    fn step(self: *RadioGroup, by: usize) void {
        var i = self.selected;
        for (self.options) |_| {
            i = (i + by) % self.options.len;
            if (!self.isDisabled(i)) break;
        } else return;
        self.selected = i;
    }

    fn isDisabled(self: RadioGroup, i: usize) bool {
        return i < self.disabled.len and self.disabled[i];
    }

    pub fn selectPrevious(self: *RadioGroup) void {
        self.step(self.options.len -| 1);
    }

    /// Arrows move the selection while focused. A vertical group uses
    /// Up/Down and a horizontal one Left/Right, so the keys match what
    /// the user sees. Returns whether the key was consumed.
    pub fn handleKey(self: *RadioGroup, key: Key) bool {
        if (!self.focused) return false;
        const back = switch (self.direction) {
            .vertical => key.is(.up),
            .horizontal => key.is(.left),
        };
        const forward = switch (self.direction) {
            .vertical => key.is(.down),
            .horizontal => key.is(.right),
        };
        if (back) {
            self.selectPrevious();
            return true;
        }
        if (forward) {
            self.selectNext();
            return true;
        }
        return false;
    }

    /// A left press chooses the option under it. Returns whether the event
    /// was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *RadioGroup, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position())) return false;
        const option = switch (self.direction) {
            .vertical => event.row - area.y,
            .horizontal => blk: {
                if (event.row != area.y) return false;
                var x = area.x;
                for (0..self.options.len) |i| {
                    const end = x +| self.slotWidth(i);
                    if (end > area.right() or event.col < x) return false;
                    if (event.col < end) break :blk i;
                    x = end +| self.spacing;
                }
                return false;
            },
        };
        if (option >= self.options.len or self.isDisabled(option)) return false;
        self.selected = option;
        return true;
    }

    fn slotWidth(self: RadioGroup, i: usize) u16 {
        return text.width(self.symbolFor(i)) +| text.width(self.options[i]);
    }

    pub fn render(self: RadioGroup, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        switch (self.direction) {
            .vertical => self.renderVertical(area, buf),
            .horizontal => self.renderHorizontal(area, buf),
        }
    }

    fn styleFor(self: RadioGroup, i: usize) Style {
        if (self.isDisabled(i)) return self.disabled_style;
        if (i == self.selected) {
            return if (self.focused) self.focused_style else self.selected_style;
        }
        return self.style;
    }

    fn symbolFor(self: RadioGroup, i: usize) []const u8 {
        return if (i == self.selected) self.selected_symbol else self.unselected_symbol;
    }

    fn renderVertical(self: RadioGroup, area: Rect, buf: *Buffer) void {
        var y = area.y;
        for (self.options, 0..) |option, i| {
            if (y >= area.bottom()) break;
            const st = self.styleFor(i);
            if (i == self.selected and self.focused)
                buf.fill(.init(area.x, y, area.width, 1), " ", st);
            const x = buf.setString(area.x, y, self.symbolFor(i), area.width, st);
            const left = area.right() -| x;
            _ = buf.setString(x, y, text.truncate(option, left), left, st);
            y += 1;
        }
    }

    fn renderHorizontal(self: RadioGroup, area: Rect, buf: *Buffer) void {
        var x = area.x;
        for (self.options, 0..) |option, i| {
            if (x >= area.right()) break;
            const st = self.styleFor(i);
            const symbol = self.symbolFor(i);
            if (x +| self.slotWidth(i) > area.right()) break;
            var cx = buf.setString(x, area.y, symbol, area.right() -| x, st);
            _ = buf.setString(cx, area.y, option, area.right() -| cx, st);
            cx += text.width(option);
            x = cx + self.spacing;
        }
    }
};

const testing = std.testing;

test "checkbox reflects its state" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 1));
    defer buf.deinit();

    var cb = Checkbox{ .label = "wrap" };
    cb.render(buf.area, &buf);
    try testing.expectEqualStrings(" ", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings("w", buf.getCell(4, 0).bytes());

    cb.toggle();
    buf.reset();
    cb.render(buf.area, &buf);
    try testing.expectEqualStrings("x", buf.getCell(1, 0).bytes());
    try testing.expectEqual(@as(u16, 8), cb.width());
}

test "a focused checkbox is highlighted" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (Checkbox{ .label = "on", .focused = true }).render(buf.area, &buf);
    try testing.expect(buf.getCell(0, 0).style.mods.reverse);
    // The highlight spans the row, not just the text.
    try testing.expect(buf.getCell(9, 0).style.mods.reverse);
}

test "radio group marks exactly one option" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 3));
    defer buf.deinit();

    (RadioGroup{ .options = &.{ "red", "green", "blue" }, .selected = 1 })
        .render(buf.area, &buf);

    try testing.expectEqualStrings(" ", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings("•", buf.getCell(1, 1).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(1, 2).bytes());
}

test "radio selection wraps in both directions" {
    var group = RadioGroup{ .options = &.{ "a", "b", "c" } };
    group.selectPrevious();
    try testing.expectEqual(@as(usize, 2), group.selected);
    group.selectNext();
    try testing.expectEqual(@as(usize, 0), group.selected);
}

test "horizontal radio group lays options out in a row" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 24, 1));
    defer buf.deinit();

    (RadioGroup{
        .options = &.{ "on", "off" },
        .direction = .horizontal,
    }).render(buf.area, &buf);

    try testing.expectEqualStrings("•", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings("o", buf.getCell(4, 0).bytes());
    // Second option starts after the first plus the spacing.
    try testing.expectEqualStrings("(", buf.getCell(8, 0).bytes());
}

test "an empty radio group does not crash" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 6, 2));
    defer buf.deinit();
    var group = RadioGroup{ .options = &.{} };
    group.selectNext();
    group.render(buf.area, &buf);
}

test "space toggles a focused checkbox" {
    var cb = Checkbox{ .label = "x", .focused = true };
    try testing.expect(cb.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expect(cb.checked);
    try testing.expect(!cb.handleKey(.{ .code = .{ .char = 'q' } }));

    var unfocused = Checkbox{ .label = "x" };
    try testing.expect(!unfocused.handleKey(.{ .code = .enter }));
    try testing.expect(!unfocused.checked);
}

test "radio arrows follow the group's direction" {
    var vertical = RadioGroup{ .options = &.{ "a", "b" }, .focused = true };
    try testing.expect(vertical.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), vertical.selected);
    // Left/right mean nothing to a vertical group.
    try testing.expect(!vertical.handleKey(.{ .code = .left }));

    var horizontal = RadioGroup{
        .options = &.{ "a", "b" },
        .focused = true,
        .direction = .horizontal,
    };
    try testing.expect(horizontal.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), horizontal.selected);
    try testing.expect(!horizontal.handleKey(.{ .code = .down }));
}

test "a mixed checkbox becomes checked, and a disabled one stays" {
    var box: Checkbox = .{ .label = "all", .mixed = true, .focused = true };
    try @import("../testing.zig").expectRender(testing.allocator, 8, 1, box, "[-] all");
    _ = box.handleKey(.{ .code = .enter });
    try testing.expect(box.checked and !box.mixed);
    const press: MouseEvent = .{ .col = 5, .row = 0, .button = .left, .action = .press };
    try testing.expect(box.handleMouse(press, .init(0, 0, 20, 1)));
    try testing.expect(!box.checked);
    box.disabled = true;
    try testing.expect(!box.handleMouse(press, .init(0, 0, 20, 1)));
    try testing.expect(!box.handleKey(.{ .code = .enter }));
}

test "a radio group passes over disabled options" {
    var group: RadioGroup = .{ .options = &.{ "a", "b", "c" }, .disabled = &.{ false, true }, .direction = .horizontal };
    group.selectNext();
    try testing.expectEqual(2, group.selected);
    group.selectNext();
    try testing.expectEqual(0, group.selected);
    group.selectPrevious();
    try testing.expectEqual(2, group.selected);
    const area: Rect = .init(0, 0, 30, 1);
    var press: MouseEvent = .{ .col = 1, .row = 0, .button = .left, .action = .press };
    try testing.expect(group.handleMouse(press, area));
    try testing.expectEqual(0, group.selected);
    press.col = 8; // b
    try testing.expect(!group.handleMouse(press, area));
    press.col = 5; // between a and b
    try testing.expect(!group.handleMouse(press, area));
    group.direction = .vertical;
    press.row = 2;
    try testing.expect(group.handleMouse(press, .init(0, 0, 30, 9)));
    try testing.expectEqual(2, group.selected);
}
