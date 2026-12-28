//! `ScrollView`: a window onto content larger than its area.
//!
//! Draw the content into a `Buffer` of your own, as large as it needs to be,
//! and point `content` at it:
//!
//! ```zig
//! self.page.reset();                                  // a Buffer on the model
//! self.drawEverything(self.page.area, &self.page);
//! self.scroll.content = &self.page;
//! self.scroll.render(area, frame.buffer);
//! ```

const Scrollbar = @import("scrollbar.zig").Scrollbar;
const Viewport = @import("../viewport.zig").Viewport;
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

pub const ScrollView = struct {
    content: ?*const Buffer = null,
    /// Column and row of the content at the top left.
    x: usize = 0,
    y: usize = 0,
    focused: bool = true,
    /// Show a bar at the right and the bottom when there is more that way.
    scrollbars: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withDim(),
    dragging: enum { none, vertical, horizontal } = .none,

    fn size(self: ScrollView) geometry.Size {
        const content = self.content orelse return .{ .width = 0, .height = 0 };
        return .{ .width = content.area.width, .height = content.area.height };
    }

    const Parts = struct { view: Rect, vertical: Rect = .{}, horizontal: Rect = .{} };

    fn parts(self: ScrollView, area: Rect) Parts {
        const whole = self.size();
        var view = area;
        if (!self.scrollbars or area.width < 2 or area.height < 2) return .{ .view = view };
        // One bar takes a cell, which may make the other one necessary.
        var tall = whole.height > view.height;
        const wide = whole.width > view.width - @intFromBool(tall);
        if (wide) tall = whole.height > view.height - 1;
        view.width -= @intFromBool(tall);
        view.height -= @intFromBool(wide);
        return .{
            .view = view,
            .vertical = if (tall) .init(view.right(), view.y, 1, view.height) else .{},
            .horizontal = if (wide) .init(view.x, view.bottom(), view.width, 1) else .{},
        };
    }

    /// The part of `area` that shows content, without the bars.
    pub fn viewArea(self: ScrollView, area: Rect) Rect {
        return self.parts(area).view;
    }

    /// Scrolls to a place, or as near as the content allows.
    pub fn scrollTo(self: *ScrollView, x: usize, y: usize, area: Rect) void {
        const view = self.viewArea(area);
        self.x = @min(x, self.size().width -| view.width);
        self.y = @min(y, self.size().height -| view.height);
    }

    /// Scrolls just far enough to show `target`, a part of the content.
    pub fn reveal(self: *ScrollView, target: Rect, area: Rect) void {
        const view = self.viewArea(area);
        self.scrollTo(
            nearest(self.x, view.width, target.x, target.width),
            nearest(self.y, view.height, target.y, target.height),
            area,
        );
    }

    fn nearest(offset: usize, window: u16, at: u16, length: u16) usize {
        // Too large to fit: show its start.
        if (at < offset or length >= window) return at;
        return @max(offset, @as(usize, at) + length -| window);
    }

    /// Arrows, Page Up and Down, Home and End scroll. Returns whether the
    /// key was consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *ScrollView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.left) or key.is(.right)) {
            if (key.mods.ctrl or key.mods.alt) return false;
            self.scrollTo(if (key.is(.left)) self.x -| 4 else self.x +| 4, self.y, area);
            return true;
        }
        const move = Viewport.Move.fromKey(key) orelse return false;
        const view: Viewport = .{ .total = self.size().height, .height = self.viewArea(area).height };
        self.scrollTo(self.x, view.moved(self.y, move), area);
        return true;
    }

    /// The wheel scrolls, sideways with Shift, and the bars can be dragged.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *ScrollView, event: MouseEvent, area: Rect) bool {
        const p = self.parts(area);
        if (event.isLeft(.press)) {
            if (p.vertical.contains(event.position())) self.dragging = .vertical;
            if (p.horizontal.contains(event.position())) self.dragging = .horizontal;
        }
        if (self.dragging != .none) {
            if (event.action == .release) {
                self.dragging = .none;
                return true;
            }
            var dragged = self.bar(p, self.dragging == .vertical);
            const track = if (self.dragging == .vertical) p.vertical else p.horizontal;
            _ = dragged.handleMouse(event, track);
            if (self.dragging == .vertical) self.y = dragged.offset else self.x = dragged.offset;
            return true;
        }
        if (!area.contains(event.position())) return false;
        const sideways = event.mods.shift;
        const whole = self.size();
        const offset = event.scrolled(
            if (sideways) self.x else self.y,
            if (sideways) whole.width -| p.view.width else whole.height -| p.view.height,
        ) orelse return false;
        if (sideways) self.x = offset else self.y = offset;
        return true;
    }

    fn bar(self: ScrollView, p: Parts, vertical: bool) Scrollbar {
        return .{
            .direction = if (vertical) .vertical else .horizontal,
            .total = if (vertical) self.size().height else self.size().width,
            .offset = if (vertical) self.y else self.x,
            .visible = if (vertical) p.view.height else p.view.width,
            .style = self.bar_style,
            .track_symbol = if (vertical) "│" else "─",
            .thumb_symbol = if (vertical) "█" else "━",
        };
    }

    /// The position in the content under a position on screen, to pass a
    /// click on to what is there.
    pub fn toContent(self: ScrollView, pos: geometry.Position, area: Rect) ?geometry.Position {
        const view = self.viewArea(area);
        if (!view.contains(pos)) return null;
        const x = self.x +| (pos.x - view.x);
        const y = self.y +| (pos.y - view.y);
        if (x >= self.size().width or y >= self.size().height) return null;
        return .{ .x = @intCast(x), .y = @intCast(y) };
    }

    pub fn render(self: ScrollView, area: Rect, buf: *Buffer) void {
        const content = self.content orelse return;
        if (area.isEmpty()) return;
        const p = self.parts(area);
        buf.fill(p.view, " ", self.style);
        const x0 = @min(self.x, self.size().width -| p.view.width);
        const y0 = @min(self.y, self.size().height -| p.view.height);

        for (0..@min(p.view.height, content.area.height)) |row| {
            var col: u16 = 0;
            while (col < p.view.width and x0 + col < content.area.width) {
                const cell = content.getCell(content.area.x + @as(u16, @intCast(x0 + col)), content.area.y + @as(u16, @intCast(y0 + row)));
                const at: Rect = .init(p.view.x + col, p.view.y + @as(u16, @intCast(row)), @max(cell.width, 1), 1);
                // Half a wide character, cut by either edge, is a blank.
                const whole = cell.width > 0 and col + cell.width <= p.view.width;
                _ = buf.setCell(at.x, at.y, if (whole) cell.bytes() else " ", cell.style);
                if (whole) if (content.linkUrl(cell.link)) |url| buf.setLink(at, url);
                col += at.width;
            }
        }
        if (!p.vertical.isEmpty()) self.bar(p, true).render(p.vertical, buf);
        if (!p.horizontal.isEmpty()) self.bar(p, false).render(p.horizontal, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "content scrolls both ways" {
    var page = try Buffer.init(testing.allocator, .init(0, 0, 6, 4));
    defer page.deinit();
    for ([_][]const u8{ "ab世de", "fghijk", "lmnopq", "rstuvw" }, 0..) |line, y| _ = page.setString(0, @intCast(y), line, 6, .{});
    var view: ScrollView = .{ .content = &page };
    const area: Rect = .init(0, 0, 4, 3);
    try expectRender(testing.allocator, 4, 3, view, "ab █\nfgh│\n━──");
    view.scrollTo(3, 0, area);
    try expectRender(testing.allocator, 4, 3, view, " de█\nijk│\n──━");
    _ = view.handleKey(.{ .code = .end }, area);
    try testing.expectEqual(2, view.y);
    try testing.expectEqual(geometry.Position{ .x = 4, .y = 3 }, view.toContent(.{ .x = 1, .y = 1 }, area).?);
    view.reveal(.init(0, 1, 1, 1), area);
    try testing.expectEqual(0, view.x);
    try testing.expectEqual(1, view.y);
    try testing.expect(view.handleMouse(.{ .col = 1, .row = 0, .button = .none, .action = .scroll_up }, area));
    try testing.expectEqual(0, view.y);
    try testing.expect(view.handleMouse(.{ .col = 3, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(2, view.y);
    try testing.expect(view.handleMouse(.{ .col = 3, .row = 9, .button = .left, .action = .release }, area));
}

test "content that fits has no bars, and tiny areas are safe" {
    var page = try Buffer.init(testing.allocator, .init(0, 0, 2, 1));
    defer page.deinit();
    _ = page.setString(0, 0, "ok", 2, .{});
    var view: ScrollView = .{ .content = &page };
    try expectRender(testing.allocator, 4, 2, view, "ok");
    try expectRender(testing.allocator, 1, 1, view, "o");
    view.content = null;
    try expectRender(testing.allocator, 4, 2, view, "");
}
