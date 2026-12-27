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
    /// Items on screen, when that is not the length of the bar.
    visible: ?u16 = null,
    /// Draw nothing when everything fits.
    auto_hide: bool = false,
    /// Buttons at both ends that move by one item.
    arrows: bool = false,
    /// Move the thumb in eighths of a cell. Vertical bars only, and it
    /// draws blocks whatever `thumb_symbol` is.
    smooth: bool = false,

    /// The part of the bar between the arrows.
    fn track(self: Scrollbar, area: Rect) Rect {
        const len = if (self.orientation == .vertical) area.height else area.width;
        if (!self.arrows or len < 3) return area;
        return switch (self.orientation) {
            .vertical => .init(area.x, area.y + 1, area.width, area.height - 2),
            .horizontal => .init(area.x + 1, area.y, area.width - 2, area.height),
        };
    }

    fn page(self: Scrollbar, area: Rect) u16 {
        return self.visible orelse if (self.orientation == .vertical) area.height else area.width;
    }

    pub fn render(self: Scrollbar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const shown = self.page(area);
        if (self.total <= shown and self.auto_hide) return;

        const bar = self.track(area);
        if (bar.y != area.y or bar.x != area.x) {
            const ends: [2][]const u8 = if (self.orientation == .vertical) .{ "▲", "▼" } else .{ "◀", "▶" };
            _ = buf.setCell(area.x, area.y, ends[0], self.style);
            const last: geometry.Position = if (self.orientation == .vertical)
                .{ .x = area.x, .y = area.bottom() - 1 }
            else
                .{ .x = area.right() - 1, .y = area.y };
            _ = buf.setCell(last.x, last.y, ends[1], self.style);
        }
        const track_len = if (self.orientation == .vertical) bar.height else bar.width;

        // Content that fits needs no scrollbar.
        if (self.total <= shown) {
            self.paint(bar, 0, track_len, buf);
            return;
        }
        if (self.smooth and self.orientation == .vertical) return self.paintSmooth(bar, shown, buf);

        // Thumb size is proportional to the visible fraction, at least 1.
        const thumb_len: u16 = @max(1, @as(u16, @intCast(
            @as(u64, track_len) * shown / self.total,
        )));
        // Distribute the thumb across the track's free travel.
        const max_offset = self.total - shown;
        const travel = track_len - thumb_len;
        const clamped_offset = @min(self.offset, max_offset);
        const thumb_start: u16 = if (max_offset == 0) 0 else @intCast(
            @as(u128, clamped_offset) * travel / max_offset,
        );

        self.paint(bar, thumb_start, thumb_len, buf);
    }

    /// Places the thumb in eighths of a cell. The lower part of a cell is a
    /// block character, and the upper part the same one with its colors
    /// swapped.
    fn paintSmooth(self: Scrollbar, bar: Rect, shown: u16, buf: *Buffer) void {
        const length = @as(u64, bar.height) * 8;
        const thumb: u64 = @max(8, length * shown / self.total);
        const max_offset = self.total - shown;
        const start: u64 = @intCast(@as(u128, @min(self.offset, max_offset)) * (length - thumb) / max_offset);
        const end = start + thumb;
        for (0..bar.height) |i| {
            const y = bar.y + @as(u16, @intCast(i));
            const top = i * 8;
            const from = std.math.clamp(start, top, top + 8) - top;
            const to = std.math.clamp(end, top, top + 8) - top;
            if (from == to) {
                _ = buf.setCell(bar.x, y, self.track_symbol, self.style);
            } else if (to == 8) {
                _ = buf.setCell(bar.x, y, blocks[8 - from], self.thumb_style);
            } else {
                var swapped = self.thumb_style;
                swapped.mods.reverse = !swapped.mods.reverse;
                _ = buf.setCell(bar.x, y, blocks[8 - to], swapped);
            }
        }
    }

    const blocks = [_][]const u8{ " ", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" };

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

        const bar = self.track(area);
        const track_len, const at = switch (self.orientation) {
            .vertical => .{ bar.height, event.row -| bar.y },
            .horizontal => .{ bar.width, event.col -| bar.x },
        };
        const max_offset = self.total -| self.page(area);
        if (max_offset == 0) {
            self.offset = 0;
            return true;
        }
        if (event.action == .press and !bar.contains(event.position())) {
            const back = event.row < bar.y or event.col < bar.x;
            self.offset = if (back) self.offset -| 1 else @min(self.offset + 1, max_offset);
            return true;
        }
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

const expectRender = @import("../testing.zig").expectRender;

test "arrows move by one and leave the rest to the thumb" {
    var bar: Scrollbar = .{ .total = 40, .arrows = true, .visible = 10 };
    const area: Rect = .init(0, 0, 1, 6);
    try expectRender(testing.allocator, 1, 6, bar, "▲\n█\n│\n│\n│\n▼");
    var press: MouseEvent = .{ .col = 0, .row = 5, .button = .left, .action = .press };
    try testing.expect(bar.handleMouse(press, area));
    try testing.expectEqual(1, bar.offset);
    press.row = 0;
    _ = bar.handleMouse(press, area);
    _ = bar.handleMouse(press, area);
    try testing.expectEqual(0, bar.offset);
    press.row = 4;
    _ = bar.handleMouse(press, area);
    try testing.expectEqual(30, bar.offset);
}

test "a bar with nothing to scroll can hide" {
    try expectRender(testing.allocator, 1, 3, Scrollbar{ .total = 3, .auto_hide = true }, "");
    try expectRender(testing.allocator, 1, 3, Scrollbar{ .total = 4, .auto_hide = true, .offset = 1 }, "│\n█\n█");
}

test "a smooth thumb moves within a cell" {
    var bar: Scrollbar = .{ .total = 64, .visible = 16, .smooth = true };
    try expectRender(testing.allocator, 1, 4, bar, "█\n│\n│\n│");
    bar.offset = 8;
    try expectRender(testing.allocator, 1, 4, bar, "▄\n▄\n│\n│");
    bar.offset = 48;
    try expectRender(testing.allocator, 1, 4, bar, "│\n│\n│\n█");
}
