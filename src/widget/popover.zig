//! `Popover`: a box next to something, such as a button, for any content.
//!
//! ```zig
//! const area = popover.place(frame.area);
//! popover.render(area, frame.buffer);     // after the rest of the frame
//! self.list.render(popover.bodyArea(area), frame.buffer);
//! ```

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

pub const Side = enum { above, below, left, right };

/// The area for something of `size` next to `anchor`: on `side`, or on the
/// opposite one if there is more room. It is moved and cut to stay on
/// `screen`.
pub fn placeBeside(wanted_anchor: Rect, screen: Rect, size: geometry.Size, side: Side, alignment: rich.Alignment) Rect {
    if (screen.isEmpty()) return .{};
    // An anchor can be off the screen, after a resize for example.
    const x0 = std.math.clamp(wanted_anchor.x, screen.x, screen.right());
    const y0 = std.math.clamp(wanted_anchor.y, screen.y, screen.bottom());
    const anchor: Rect = .init(x0, y0, @min(wanted_anchor.width, screen.right() - x0), @min(wanted_anchor.height, screen.bottom() - y0));
    const above = anchor.y -| screen.y;
    const below = screen.bottom() -| anchor.bottom();
    const left = anchor.x -| screen.x;
    const right = screen.right() -| anchor.right();
    const wanted = if (side == .above or side == .below) size.height else size.width;
    const room, const other = switch (side) {
        .above => .{ above, below },
        .below => .{ below, above },
        .left => .{ left, right },
        .right => .{ right, left },
    };
    const flip = room < wanted and other > room;
    const at: Side = if (!flip) side else switch (side) {
        .above => .below,
        .below => .above,
        .left => .right,
        .right => .left,
    };
    const depth = @min(wanted, if (flip) other else room);
    switch (at) {
        .above, .below => {
            const w = @min(size.width, screen.width);
            const x = shifted(anchor.x, anchor.width, w, alignment, screen.x, screen.right());
            return .init(x, if (at == .above) anchor.y - depth else anchor.bottom(), w, depth);
        },
        .left, .right => {
            const h = @min(size.height, screen.height);
            const y = shifted(anchor.y, anchor.height, h, alignment, screen.y, screen.bottom());
            return .init(if (at == .left) anchor.x - depth else anchor.right(), y, depth, h);
        },
    }
}

fn shifted(start: u16, length: u16, size: u16, alignment: rich.Alignment, lo: u16, hi: u16) u16 {
    const wanted = switch (alignment) {
        .left => start,
        .center => (start +| length / 2) -| size / 2,
        .right => (start +| length) -| size,
    };
    return std.math.clamp(wanted, lo, hi - size);
}

pub const Popover = struct {
    /// What it belongs to.
    anchor: Rect,
    /// Of the content, without the border.
    size: geometry.Size,
    side: Side = .below,
    /// Which edges line up.
    alignment: rich.Alignment = .left,
    title: []const u8 = "",
    borders: block_mod.BorderSet = .rounded,
    style: Style = .{},

    fn block(self: Popover) block_mod.Block {
        return .{ .title = self.title, .borders = self.borders, .style = self.style };
    }

    /// Where it goes on `screen`.
    pub fn place(self: Popover, screen: Rect) Rect {
        return placeBeside(self.anchor, screen, .{ .width = self.size.width +| 2, .height = self.size.height +| 2 }, self.side, self.alignment);
    }

    pub fn bodyArea(self: Popover, area: Rect) Rect {
        return self.block().innerArea(area);
    }

    /// Draws the empty box. `area` comes from `place`.
    pub fn render(self: Popover, area: Rect, buf: *Buffer) void {
        buf.fill(area, " ", self.style);
        self.block().render(area, buf);
    }
};

test "a popover flips and stays on screen" {
    const testing = std.testing;
    const screen: Rect = .init(0, 0, 20, 10);
    var popover: Popover = .{ .anchor = .init(2, 1, 6, 1), .size = .{ .width = 8, .height = 3 } };
    try testing.expectEqual(Rect.init(2, 2, 10, 5), popover.place(screen));
    popover.anchor = .init(15, 8, 4, 1);
    try testing.expectEqual(Rect.init(10, 3, 10, 5), popover.place(screen));
    popover.side = .right;
    popover.alignment = .center;
    try testing.expectEqual(Rect.init(5, 5, 10, 5), popover.place(screen));
    popover.side = .above;
    popover.alignment = .right;
    popover.size = .{ .width = 99, .height = 99 };
    try testing.expectEqual(Rect.init(0, 0, 20, 8), popover.place(screen));
    try testing.expectEqual(Rect.init(1, 1, 18, 6), popover.bodyArea(popover.place(screen)));
    try testing.expect(popover.place(.{}).isEmpty());
}
