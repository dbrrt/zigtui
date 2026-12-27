//! `Button`: a focusable, activatable label.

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

pub const Button = struct {
    label: []const u8,
    focused: bool = false,
    disabled: bool = false,
    /// Working. Shows `busy_symbol` and does not react.
    busy: bool = false,
    /// Give it the frame of a `Spinner` to have it move.
    busy_symbol: []const u8 = "⋯",
    variant: enum { plain, primary, danger } = .plain,
    primary_style: Style = Style.default.withBold(),
    danger_style: Style = Style.default.withFg(.red),
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    left_bracket: []const u8 = "[ ",
    right_bracket: []const u8 = " ]",

    /// True when this key press activates the button, i.e. Enter or
    /// Space on a focused, enabled button. Buttons hold no state of
    /// their own, so the caller decides what activation means.
    pub fn handleKey(self: Button, key: Key) bool {
        if (!self.focused or self.disabled or self.busy) return false;
        return key.is(.enter) or key.matches(' ', .{});
    }

    /// True when this event activates the button: a left press on it.
    /// `area` is the one passed to `render`.
    pub fn handleMouse(self: Button, event: MouseEvent, area: Rect) bool {
        const target: Rect = .init(area.x, area.y, @min(self.width(), area.width), @min(1, area.height));
        return !self.disabled and !self.busy and event.isLeft(.press) and target.contains(event.position());
    }

    pub fn width(self: Button) u16 {
        return text.width(self.left_bracket) + text.width(self.label) +
            text.width(self.right_bracket) + if (self.busy) text.width(self.busy_symbol) + 1 else 0;
    }

    pub fn render(self: Button, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = if (self.disabled or self.busy)
            self.disabled_style
        else if (self.focused)
            self.focused_style
        else switch (self.variant) {
            .plain => self.style,
            .primary => self.primary_style,
            .danger => self.danger_style,
        };

        var x = buf.setString(area.x, area.y, self.left_bracket, area.width, st);
        if (self.busy) {
            x = buf.setString(x, area.y, self.busy_symbol, area.right() -| x, st);
            x = buf.setString(x, area.y, " ", area.right() -| x, st);
        }
        x = buf.setString(x, area.y, self.label, area.right() -| x, st);
        _ = buf.setString(x, area.y, self.right_bracket, area.right() -| x, st);
    }
};

const testing = std.testing;

test "a focused button activates on enter and space" {
    const button = Button{ .label = "Save", .focused = true };
    try testing.expect(button.handleKey(.{ .code = .enter }));
    try testing.expect(button.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expect(!button.handleKey(.{ .code = .{ .char = 'x' } }));
}

test "unfocused and disabled buttons never activate" {
    try testing.expect(!(Button{ .label = "a" }).handleKey(.{ .code = .enter }));
    try testing.expect(!(Button{
        .label = "a",
        .focused = true,
        .disabled = true,
    }).handleKey(.{ .code = .enter }));
}

test "button renders its brackets and label" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    const button = Button{ .label = "OK" };
    button.render(buf.area, &buf);

    try testing.expectEqualStrings("[", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("O", buf.getCell(2, 0).bytes());
    try testing.expectEqualStrings("]", buf.getCell(5, 0).bytes());
    try testing.expectEqual(@as(u16, 6), button.width());
}

test "focus and disabled states are styled differently" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (Button{ .label = "OK", .focused = true }).render(buf.area, &buf);
    try testing.expect(buf.getCell(0, 0).style.mods.reverse);

    buf.reset();
    (Button{ .label = "OK", .disabled = true }).render(buf.area, &buf);
    try testing.expect(buf.getCell(0, 0).style.mods.dim);
}

test "a busy button shows it and does not react" {
    var button: Button = .{ .label = "Save", .focused = true };
    const press: MouseEvent = .{ .col = 7, .row = 0, .button = .left, .action = .press };
    try testing.expect(button.handleMouse(press, .init(0, 0, 20, 1)));
    try testing.expect(!button.handleMouse(press, .init(0, 0, 7, 1)));
    button.busy = true;
    try testing.expect(!button.handleMouse(press, .init(0, 0, 20, 1)));
    try testing.expect(!button.handleKey(.{ .code = .enter }));
    try @import("../testing.zig").expectRender(testing.allocator, 12, 1, button, "[ ⋯ Save ]");
    try testing.expectEqual(10, button.width());
}
