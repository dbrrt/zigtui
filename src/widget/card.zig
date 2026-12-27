//! `Card`: a box with a header, a body and a footer, ruled off from each
//! other. Render the body into `bodyArea`.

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

pub const Card = struct {
    /// Rows at the top and bottom, left out when null.
    header: ?Content = null,
    /// At the right end of the header.
    extra: ?Content = null,
    footer: ?Content = null,
    borders: block_mod.BorderSet = .rounded,
    padding: block_mod.Padding = .symmetric(1, 0),
    focused: bool = false,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    footer_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},

    const Parts = struct { header: ?u16 = null, footer: ?u16 = null, body: Rect };

    fn parts(self: Card, area: Rect) Parts {
        var body = (block_mod.Block{}).innerArea(area);
        var out: Parts = .{ .body = body };
        if ((self.header != null or self.extra != null) and body.height > 0) {
            out.header = body.y;
            const used = @min(2, body.height);
            body.y += used;
            body.height -= used;
        }
        if (self.footer != null and body.height > 1) {
            out.footer = body.bottom() - 1;
            body.height -= 2;
        }
        out.body = body;
        return out;
    }

    pub fn bodyArea(self: Card, area: Rect) Rect {
        const body = self.parts(area).body;
        const p = self.padding;
        const left = @min(p.left, body.width);
        const top = @min(p.top, body.height);
        return .init(body.x + left, body.y + top, body.width - left -| p.right, body.height - top -| p.bottom);
    }

    /// Height it needs around a body of this height.
    pub fn height(self: Card, body_height: u16) u16 {
        var h = body_height +| 2 +| self.padding.top +| self.padding.bottom;
        if (self.header != null or self.extra != null) h +|= 2;
        if (self.footer != null) h +|= 2;
        return h;
    }

    pub fn render(self: Card, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const line = if (self.focused) self.focused_border_style else self.border_style;
        buf.fill(area, " ", self.style);
        (block_mod.Block{ .borders = self.borders, .style = line }).render(area, buf);
        const p = self.parts(area);
        const inner = (block_mod.Block{}).innerArea(area);
        const x = inner.x + @min(self.padding.left, inner.width);
        const width = inner.right() -| self.padding.right -| x;
        if (p.header) |y| {
            var room = width;
            if (self.extra) |extra| {
                const w = @min(extra.width(), width);
                extra.draw(.init(x + width - w, y, w, 1), buf, self.footer_style, .right, "");
                room = width - w -| 1;
            }
            if (self.header) |header| header.draw(.init(x, y, room, 1), buf, self.title_style, .left, "…");
            if (y + 1 < inner.bottom()) self.rule(area, y + 1, line, buf);
        }
        if (p.footer) |y| {
            self.footer.?.draw(.init(x, y, width, 1), buf, self.footer_style, .left, "…");
            self.rule(area, y - 1, line, buf);
        }
    }

    fn rule(self: Card, area: Rect, y: u16, st: Style, buf: *Buffer) void {
        if (area.width < 2) return;
        const b = self.borders;
        buf.fill(.init(area.x + 1, y, area.width - 2, 1), b.horizontal, st);
        _ = buf.setCell(area.x, y, block_mod.joinLines(b.vertical, block_mod.joinLines(b.bottom_left, b.top_left)), st);
        _ = buf.setCell(area.right() - 1, y, block_mod.joinLines(b.vertical, block_mod.joinLines(b.bottom_right, b.top_right)), st);
    }
};

const expectRender = @import("../testing.zig").expectRender;

test "a card rules off its header and footer" {
    const card: Card = .{ .header = .{ .text = "Order 42" }, .extra = .{ .text = "new" }, .footer = .{ .text = "2 items" } };
    try expectRender(std.testing.allocator, 16, 7, card,
        \\╭──────────────╮
        \\│ Order 42 new │
        \\├──────────────┤
        \\│              │
        \\├──────────────┤
        \\│ 2 items      │
        \\╰──────────────╯
    );
    try std.testing.expectEqual(Rect.init(2, 3, 12, 1), card.bodyArea(.init(0, 0, 16, 7)));
    try std.testing.expectEqual(7, card.height(1));
    for (0..8) |w| for (0..8) |h| {
        var buf = try Buffer.init(std.testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        card.render(buf.area, &buf);
        _ = card.bodyArea(buf.area);
    };
}
