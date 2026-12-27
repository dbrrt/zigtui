//! `Collapsible`: a heading that shows or hides what is under it.
//!
//! Render the body into `bodyArea`, which is empty while closed.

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

pub const Collapsible = struct {
    title: Content = .{ .text = "" },
    expanded: bool = false,
    focused: bool = false,
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",
    /// Columns the body is moved to the right.
    indent: u16 = 2,

    pub fn toggle(self: *Collapsible) void {
        self.expanded = !self.expanded;
    }

    /// Rows it takes with a body of this height.
    pub fn height(self: Collapsible, body_height: u16) u16 {
        return if (self.expanded) body_height +| 1 else 1;
    }

    pub fn bodyArea(self: Collapsible, area: Rect) Rect {
        if (!self.expanded or area.height < 2) return .{};
        const indent = @min(self.indent, area.width);
        return .init(area.x + indent, area.y + 1, area.width - indent, area.height - 1);
    }

    /// Enter and Space toggle, Right opens and Left closes. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Collapsible, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle();
        } else if (key.is(.right)) {
            self.expanded = true;
        } else if (key.is(.left)) {
            self.expanded = false;
        } else return false;
        return true;
    }

    /// A left press on the heading toggles. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Collapsible, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position()) or event.row != area.y) return false;
        self.toggle();
        return true;
    }

    /// Draws the heading only.
    pub fn render(self: Collapsible, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = if (self.focused) self.focused_style else self.style;
        if (self.focused) buf.fill(.init(area.x, area.y, area.width, 1), " ", st);
        const x = buf.setString(area.x, area.y, if (self.expanded) self.expanded_symbol else self.collapsed_symbol, area.width, st);
        self.title.draw(.init(x, area.y, area.right() - x, 1), buf, st, .left, "…");
    }
};

test "a collapsible opens, closes and reports its body" {
    var section: Collapsible = .{ .title = .{ .text = "Allergens" }, .focused = true };
    const area: Rect = .init(0, 0, 9, 4);
    try std.testing.expect(section.bodyArea(area).isEmpty());
    try @import("../testing.zig").expectRender(std.testing.allocator, 9, 1, section, "▸ Allerg…");
    try std.testing.expect(section.handleMouse(.{ .col = 3, .row = 0, .button = .left, .action = .press }, area));
    try std.testing.expectEqual(Rect.init(2, 1, 7, 3), section.bodyArea(area));
    try std.testing.expectEqual(4, section.height(3));
    try std.testing.expect(section.handleKey(.{ .code = .left }));
    try std.testing.expect(!section.expanded);
    try std.testing.expect(!section.handleKey(.{ .code = .down }));
    try std.testing.expect(!section.handleMouse(.{ .col = 3, .row = 2, .button = .left, .action = .press }, area));
}
