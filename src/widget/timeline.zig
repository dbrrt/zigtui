//! `Timeline`: events one below the other, along a line.

const Level = @import("badge.zig").Level;
const viewport = @import("../viewport.zig");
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

pub const TimelineEvent = struct {
    /// Already written out, such as "19:04".
    time: []const u8 = "",
    title: Content,
    /// Wrapped under the title.
    detail: ?Content = null,
    level: Level = .neutral,
};

pub const Timeline = struct {
    events: []const TimelineEvent,
    /// First visible event.
    offset: usize = 0,
    focused: bool = true,
    /// Columns for the times, 0 for as many as the longest takes.
    time_width: u16 = 0,
    /// Blank rows between events.
    gap: u16 = 0,
    /// One sign for all events. Without it, those with a level have the sign
    /// of the level.
    symbol: ?[]const u8 = null,
    time_style: Style = Style.default.withDim(),
    title_style: Style = .{},
    detail_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// Column of the line.
    fn lineColumn(self: *const Timeline, width: u16) u16 {
        var w = self.time_width;
        if (w == 0) for (self.events) |event| {
            w = @max(w, text.width(event.time));
        };
        return if (w == 0) 0 else @min(w +| 1, width / 2);
    }

    const Rows = struct {
        timeline: *const Timeline,
        width: u16,

        pub fn heightOf(self: Rows, i: usize) u16 {
            const event = self.timeline.events[i];
            const detail = if (event.detail) |d| d.wrappedHeight(self.width) else 0;
            const gap = if (i + 1 < self.timeline.events.len) self.timeline.gap else 0;
            return 1 +| detail +| gap;
        }
    };

    fn rows(self: *const Timeline, width: u16) Rows {
        return .{ .timeline = self, .width = width -| self.lineColumn(width) -| 2 };
    }

    /// Rows needed at this width.
    pub fn lineCount(self: *const Timeline, width: u16) usize {
        const all = self.rows(width);
        var n: usize = 0;
        for (0..self.events.len) |i| n += all.heightOf(i);
        return n;
    }

    /// Up, Down, paging, Home and End scroll by event. Returns whether the
    /// key was consumed.
    pub fn handleKey(self: *Timeline, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const move = viewport.Viewport.Move.fromKey(key) orelse return false;
        const view: viewport.Viewport = .{ .total = self.events.len, .height = @max(1, area.height / 2) };
        self.offset = @min(view.moved(self.offset, move), viewport.unevenMaxOffset(self.rows(area.width), self.events.len, area.height));
        return true;
    }

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *Timeline, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const max = viewport.unevenMaxOffset(self.rows(area.width), self.events.len, area.height);
        self.offset = event.scrolled(self.offset, max) orelse return false;
        return true;
    }

    pub fn render(self: Timeline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const column = self.lineColumn(area.width);
        const all = self.rows(area.width);
        const x = area.x + column;
        var y: u32 = area.y;
        for (self.events[@min(self.offset, self.events.len)..], self.offset..) |event, i| {
            if (y >= area.bottom()) return;
            const top: u16 = @intCast(y);
            const h = all.heightOf(i);
            (Content{ .text = event.time }).draw(.init(area.x, top, column -| 1, 1), buf, self.time_style, .right, "");
            if (i + 1 < self.events.len) buf.fill(.init(x, top, 1, @min(h, area.bottom() - top)), "│", self.border_style);
            _ = buf.setCell(x, top, self.symbol orelse if (event.level == .neutral) "●" else event.level.symbol(), Style.default.withFg(event.level.color()));
            const body: Rect = .init(@min(x + 2, area.right()), top, area.right() -| (x + 2), @min(h, area.bottom() - top));
            event.title.draw(.init(body.x, body.y, body.width, @min(1, body.height)), buf, self.title_style, .left, "…");
            if (event.detail) |detail| if (body.height > 1)
                detail.drawWrapped(.init(body.x, body.y + 1, body.width, body.height - 1), buf, self.detail_style, .left);
            y += h;
        }
    }
};

test "events with details of different heights" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var line: Timeline = .{ .events = &.{
        .{ .time = "19:04", .title = .{ .text = "Order sent" }, .detail = .{ .text = "2 ramen and one tea" }, .level = .info },
        .{ .time = "9:30", .title = .{ .text = "Paid" }, .level = .success },
        .{ .title = .{ .text = "Closed" } },
    } };
    try expectRender(testing.allocator, 20, 6, line,
        \\19:04 i Order sent
        \\      │ 2 ramen and
        \\      │ one tea
        \\ 9:30 ✓ Paid
        \\      ● Closed
    );
    try testing.expectEqual(5, line.lineCount(20));
    const area: Rect = .init(0, 0, 20, 2);
    try testing.expect(line.handleKey(.{ .code = .end }, area));
    try expectRender(testing.allocator, 20, 2, line, " 9:30 ✓ Paid\n      ● Closed");
    for (0..8) |w| for (0..4) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        line.render(buf.area, &buf);
        _ = line.handleKey(.{ .code = .page_up }, buf.area);
    };
}
