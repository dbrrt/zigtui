//! `Tooltip`: a line or two of help next to a control.
//!
//! ```zig
//! if (self.show_help) (zui.Tooltip{
//!     .anchor = self.focus.areas.get(self.focus.current),
//!     .content = .{ .text = "Leave empty for no egg" },
//! }).render(frame.area, frame.buffer);
//! ```

const popover = @import("popover.zig");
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

pub const Tooltip = struct {
    anchor: Rect,
    content: Content,
    side: popover.Side = .above,
    alignment: rich.Alignment = .left,
    max_width: u16 = 32,
    style: Style = Style.default.withReverse(),

    pub fn place(self: Tooltip, screen: Rect) Rect {
        const room = @min(self.max_width, screen.width) -| 2;
        const w = @min(self.content.width(), room);
        if (w == 0) return .{};
        return popover.placeBeside(self.anchor, screen, .{ .width = w + 2, .height = self.content.wrappedHeight(w) }, self.side, self.alignment);
    }

    /// Draws it next to the anchor. `area` is what it must stay in, usually
    /// the screen. Call it after the rest of the frame.
    pub fn render(self: Tooltip, area: Rect, buf: *Buffer) void {
        const box = self.place(area);
        if (box.isEmpty()) return;
        buf.fill(box, " ", self.style);
        self.content.drawWrapped(.init(box.x + @min(1, box.width), box.y, box.width -| 2, box.height), buf, self.style, .left);
    }
};

test "a tooltip goes above, or below when there is no room" {
    const expectRender = @import("../testing.zig").expectRender;
    var tip: Tooltip = .{ .anchor = .init(3, 2, 5, 1), .content = .{ .text = "no egg" } };
    try expectRender(std.testing.allocator, 14, 3, tip, "\n    no egg");
    tip.anchor.y = 0;
    tip.max_width = 6;
    try expectRender(std.testing.allocator, 14, 3, tip, "\n    no\n    egg");
    tip.content = .{ .text = "" };
    try expectRender(std.testing.allocator, 14, 3, tip, "");
    try expectRender(std.testing.allocator, 2, 1, tip, "");
}
