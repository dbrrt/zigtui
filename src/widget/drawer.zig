//! `Drawer`: a panel that opens from an edge of the screen, over the content
//! or beside it. Render its content into `bodyArea`.

const block_mod = @import("block.zig");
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

pub const Drawer = struct {
    is_open: bool = false,
    edge: enum { left, right, top, bottom } = .left,
    /// How far it reaches into the screen.
    size: geometry.Constraint = .{ .percentage = 30 },
    title: []const u8 = "",
    borders: block_mod.BorderSet = .plain,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),

    /// The panel's area on `screen`. Empty while closed.
    pub fn place(self: Drawer, screen: Rect) Rect {
        if (!self.is_open) return .{};
        return self.split(screen)[0];
    }

    /// What the panel leaves free. Lay the content out in it to have the
    /// drawer beside it, or in all of `screen` to have it on top.
    pub fn rest(self: Drawer, screen: Rect) Rect {
        return if (self.is_open) self.split(screen)[1] else screen;
    }

    fn split(self: Drawer, screen: Rect) [2]Rect {
        const direction: geometry.Direction = switch (self.edge) {
            .left, .right => .horizontal,
            .top, .bottom => .vertical,
        };
        if (self.edge == .left or self.edge == .top)
            return geometry.areas(2, screen, direction, .{ self.size, .fill }, .{});
        const parts = geometry.areas(2, screen, direction, .{ .fill, self.size }, .{});
        return .{ parts[1], parts[0] };
    }

    /// One line, on the side facing the content.
    fn block(self: Drawer) block_mod.Block {
        var sides: block_mod.Sides = .none;
        switch (self.edge) {
            .left => sides.right = true,
            .right => sides.left = true,
            .top => sides.bottom = true,
            .bottom => sides.top = true,
        }
        return .{ .borders = self.borders, .sides = sides, .style = self.style };
    }

    pub fn bodyArea(self: Drawer, area: Rect) Rect {
        var body = self.block().innerArea(area);
        if (self.title.len > 0 and body.height > 0) {
            body.y += 1;
            body.height -= 1;
        }
        return body;
    }

    /// Escape closes it. Returns whether the key was consumed.
    pub fn handleKey(self: *Drawer, key: Key) bool {
        if (!self.is_open or !key.is(.escape)) return false;
        self.is_open = false;
        return true;
    }

    /// Draws the empty panel. `area` comes from `place`. Call it after the
    /// content.
    pub fn render(self: Drawer, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        self.block().render(area, buf);
        const inner = self.block().innerArea(area);
        if (inner.isEmpty()) return;
        _ = buf.setString(inner.x, inner.y, text.truncate(self.title, inner.width), inner.width, self.title_style);
    }
};

test "a drawer opens from each edge" {
    const testing = std.testing;
    const screen: Rect = .init(0, 0, 10, 6);
    var drawer: Drawer = .{ .size = .{ .length = 4 }, .title = "Cart" };
    try testing.expectEqual(screen, drawer.rest(screen));
    try testing.expect(drawer.place(screen).isEmpty());
    drawer.is_open = true;
    try testing.expectEqual(Rect.init(0, 0, 4, 6), drawer.place(screen));
    try testing.expectEqual(Rect.init(4, 0, 6, 6), drawer.rest(screen));
    drawer.edge = .bottom;
    try testing.expectEqual(Rect.init(0, 2, 10, 4), drawer.place(screen));
    try testing.expectEqual(Rect.init(0, 4, 10, 2), drawer.bodyArea(drawer.place(screen)));
    drawer.edge = .right;
    try testing.expectEqual(Rect.init(6, 0, 4, 6), drawer.place(screen));
    try @import("../testing.zig").expectRender(testing.allocator, 5, 2, drawer, "│Cart\n│");
    try testing.expect(drawer.handleKey(.{ .code = .escape }));
    try testing.expect(!drawer.handleKey(.{ .code = .escape }));
}
