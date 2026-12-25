//! `Scrollbar`: a track and thumb showing position within a longer list.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Scrollbar = struct {
    /// Total number of items in the scrollable content.
    total: usize,
    /// Index of the first visible item.
    offset: usize = 0,
    orientation: enum { vertical, horizontal } = .vertical,
    track_symbol: []const u8 = "│",
    thumb_symbol: []const u8 = "█",
    style: Style = Style.default.withDim(),
    thumb_style: Style = .{},

    pub fn render(self: Scrollbar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const track_len = switch (self.orientation) {
            .vertical => area.height,
            .horizontal => area.width,
        };
        if (track_len == 0) return;

        // Content that fits needs no scrollbar.
        if (self.total <= track_len) {
            self.paint(area, 0, track_len, buf);
            return;
        }

        // Thumb size is proportional to the visible fraction, at least 1.
        const thumb_len: u16 = @max(1, @as(u16, @intCast(
            @as(u32, track_len) * track_len / self.total,
        )));
        // Distribute the thumb across the track's free travel.
        const max_offset = self.total - track_len;
        const travel = track_len - thumb_len;
        const clamped_offset = @min(self.offset, max_offset);
        const thumb_start: u16 = if (max_offset == 0) 0 else @intCast(
            @as(u32, @intCast(clamped_offset)) * travel / max_offset,
        );

        self.paint(area, thumb_start, thumb_len, buf);
    }

    /// A left press on the bar, or a drag, moves `offset` so the thumb sits
    /// under the pointer. Returns whether the event was consumed.
    ///
    /// A drag counts wherever the pointer is, so it does not end when the
    /// pointer slips off the bar. Pass one on only if its press was
    /// consumed here.
    pub fn handleMouse(self: *Scrollbar, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty()) return false;
        if (event.isLeft(.press)) {
            if (!area.contains(event.position())) return false;
        } else if (!event.isLeft(.drag)) return false;

        const track_len, const at = switch (self.orientation) {
            .vertical => .{ area.height, event.row -| area.y },
            .horizontal => .{ area.width, event.col -| area.x },
        };
        if (self.total <= track_len) {
            self.offset = 0;
            return true;
        }
        const max_offset = self.total - track_len;
        const last = @max(1, track_len - 1);
        self.offset = (max_offset * @min(at, last) + last / 2) / last;
        return true;
    }

    fn paint(self: Scrollbar, area: Rect, thumb_start: u16, thumb_len: u16, buf: *Buffer) void {
        const track_len = switch (self.orientation) {
            .vertical => area.height,
            .horizontal => area.width,
        };
        var i: u16 = 0;
        while (i < track_len) : (i += 1) {
            const on_thumb = i >= thumb_start and i < thumb_start + thumb_len;
            const symbol = if (on_thumb) self.thumb_symbol else self.track_symbol;
            const st = if (on_thumb) self.thumb_style else self.style;
            switch (self.orientation) {
                .vertical => _ = buf.setCell(area.x, area.y + i, symbol, st),
                .horizontal => _ = buf.setCell(area.x + i, area.y, symbol, st),
            }
        }
    }
};

const testing = std.testing;

fn thumbRows(buf: *const Buffer, x: u16) [2]u16 {
    var first: u16 = 0;
    var count: u16 = 0;
    var y: u16 = 0;
    while (y < buf.area.height) : (y += 1) {
        if (std.mem.eql(u8, buf.getCell(x, y).bytes(), "█")) {
            if (count == 0) first = y;
            count += 1;
        }
    }
    return .{ first, count };
}

test "thumb sits at the top when unscrolled" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 10));
    defer buf.deinit();

    (Scrollbar{ .total = 100, .offset = 0 }).render(buf.area, &buf);
    const t = thumbRows(&buf, 0);
    try testing.expectEqual(@as(u16, 0), t[0]);
    try testing.expectEqual(@as(u16, 1), t[1]);
}

test "thumb reaches the bottom at maximum scroll" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 10));
    defer buf.deinit();

    // 100 items in a 10-row viewport: the last offset is 90.
    (Scrollbar{ .total = 100, .offset = 90 }).render(buf.area, &buf);
    const t = thumbRows(&buf, 0);
    try testing.expectEqual(@as(u16, 9), t[0]);
}

test "thumb grows with the visible fraction" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 10));
    defer buf.deinit();

    (Scrollbar{ .total = 20, .offset = 0 }).render(buf.area, &buf);
    // Half the content is visible, so the thumb covers half the track.
    try testing.expectEqual(@as(u16, 5), thumbRows(&buf, 0)[1]);
}

test "content that fits fills the track" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 5));
    defer buf.deinit();

    (Scrollbar{ .total = 3 }).render(buf.area, &buf);
    try testing.expectEqual(@as(u16, 5), thumbRows(&buf, 0)[1]);
}

test "an out-of-range offset does not overflow the track" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 1, 4));
    defer buf.deinit();

    (Scrollbar{ .total = 10, .offset = 9999 }).render(buf.area, &buf);
    const t = thumbRows(&buf, 0);
    try testing.expect(t[0] + t[1] <= 4);
}

test "press and drag move the offset, clamped to the ends" {
    var bar = Scrollbar{ .total = 100 };
    const area = Rect.init(5, 2, 1, 10);
    var event: MouseEvent = .{ .col = 5, .row = 11, .button = .left, .action = .press };
    try testing.expect(bar.handleMouse(event, area));
    try testing.expectEqual(@as(usize, 90), bar.offset);

    // Off the bar sideways, then past the top.
    event = .{ .col = 0, .row = 5, .button = .left, .action = .drag };
    try testing.expect(bar.handleMouse(event, area));
    try testing.expectEqual(@as(usize, 30), bar.offset);
    event.row = 0;
    try testing.expect(bar.handleMouse(event, area));
    try testing.expectEqual(@as(usize, 0), bar.offset);

    event.action = .press;
    try testing.expect(!bar.handleMouse(event, area));
    event.action = .release;
    try testing.expect(!bar.handleMouse(event, area));
}

test "a one-row bar and content that fits do not divide by zero" {
    var bar = Scrollbar{ .total = 5 };
    const press: MouseEvent = .{ .col = 0, .row = 0, .button = .left, .action = .press };
    try testing.expect(bar.handleMouse(press, Rect.init(0, 0, 1, 1)));
    try testing.expect(bar.handleMouse(press, Rect.init(0, 0, 1, 9)));
    try testing.expectEqual(@as(usize, 0), bar.offset);
}
