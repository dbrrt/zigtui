//! `Switch`: an on/off control that reads as a state rather than a
//! checkbox. Use it for settings that take effect immediately.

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

pub const Switch = struct {
    on: bool = false,
    label: []const u8 = "",
    focused: bool = false,
    disabled: bool = false,
    style: Style = .{},
    /// Applied to the indicator when on.
    on_style: Style = Style.default.withFg(.green),
    off_style: Style = Style.default.withDim(),
    disabled_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    on_symbol: []const u8 = "●",
    off_symbol: []const u8 = "○",
    on_text: []const u8 = "on",
    off_text: []const u8 = "off",

    pub fn toggle(self: *Switch) void {
        self.on = !self.on;
    }

    /// Space and Enter toggle; Left and Right set the state explicitly.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Switch, key: Key) bool {
        if (!self.focused or self.disabled) return false;
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle();
            return true;
        }
        if (key.is(.left)) {
            self.on = false;
            return true;
        }
        if (key.is(.right)) {
            self.on = true;
            return true;
        }
        return false;
    }

    /// A left press on the switch or its label toggles. Returns whether the
    /// event was consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Switch, event: MouseEvent, area: Rect) bool {
        const target: Rect = .init(area.x, area.y, @min(self.width(), area.width), @min(1, area.height));
        if (self.disabled or !event.isLeft(.press) or !target.contains(event.position())) return false;
        self.toggle();
        return true;
    }

    pub fn width(self: Switch) u16 {
        var w: u16 = 0;
        if (self.label.len > 0) w += text.width(self.label) + 1;
        w += text.width(if (self.on) self.on_symbol else self.off_symbol) + 1;
        w += text.width(if (self.on) self.on_text else self.off_text);
        return w;
    }

    pub fn render(self: Switch, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        const label_style = if (self.disabled) self.disabled_style else if (self.focused) self.focused_style else self.style;
        if (self.focused) buf.fill(.init(area.x, area.y, area.width, 1), " ", label_style);

        var x = area.x;
        if (self.label.len > 0) {
            x = buf.setString(x, area.y, self.label, area.width, label_style);
            x = buf.setString(x, area.y, " ", area.right() -| x, label_style);
        }

        // The indicator keeps its own color so the state stays readable
        // even while the row is highlighted.
        const state_style = if (self.disabled) self.disabled_style else if (self.on) self.on_style else self.off_style;
        x = buf.setString(
            x,
            area.y,
            if (self.on) self.on_symbol else self.off_symbol,
            area.right() -| x,
            state_style,
        );
        x = buf.setString(x, area.y, " ", area.right() -| x, state_style);
        _ = buf.setString(
            x,
            area.y,
            if (self.on) self.on_text else self.off_text,
            area.right() -| x,
            state_style,
        );
    }
};

const testing = std.testing;

test "space toggles a focused switch" {
    var sw = Switch{ .focused = true };
    try testing.expect(sw.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expect(sw.on);
    try testing.expect(sw.handleKey(.{ .code = .enter }));
    try testing.expect(!sw.on);
}

test "left and right set the state explicitly" {
    var sw = Switch{ .focused = true };
    _ = sw.handleKey(.{ .code = .right });
    try testing.expect(sw.on);
    // Right again is idempotent, not a toggle.
    _ = sw.handleKey(.{ .code = .right });
    try testing.expect(sw.on);
    _ = sw.handleKey(.{ .code = .left });
    try testing.expect(!sw.on);
}

test "an unfocused switch ignores keys" {
    var sw = Switch{};
    try testing.expect(!sw.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expect(!sw.on);
}

test "switch renders its label and state" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 16, 1));
    defer buf.deinit();

    var sw = Switch{ .label = "sound" };
    sw.render(buf.area, &buf);
    try testing.expectEqualStrings("s", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("○", buf.getCell(6, 0).bytes());
    try testing.expectEqualStrings("o", buf.getCell(8, 0).bytes());

    sw.toggle();
    buf.reset();
    sw.render(buf.area, &buf);
    try testing.expectEqualStrings("●", buf.getCell(6, 0).bytes());
    try testing.expectEqual(@as(u16, 10), sw.width());
}

test "a click toggles a switch unless it is disabled" {
    var sw: Switch = .{ .label = "sound" };
    const area: Rect = .init(0, 0, 20, 1);
    var press: MouseEvent = .{ .col = 7, .row = 0, .button = .left, .action = .press };
    try testing.expect(sw.handleMouse(press, area));
    try testing.expect(sw.on);
    press.col = 15;
    try testing.expect(!sw.handleMouse(press, area));
    press.col = 0;
    sw.disabled = true;
    try testing.expect(!sw.handleMouse(press, area));
}
