//! `Minimap`: the shape of a whole file in a few columns, with the part on
//! screen marked. One character of it stands for four lines.

const text = @import("../text.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
pub const Minimap = struct {
    content: []const u8 = "",
    /// The first line on screen, counted from zero, and how many there are.
    top: usize = 0,
    visible: u16 = 0,
    /// Lines to point out, such as errors or matches.
    marks: []const Mark = &.{},
    /// Columns of the file in one column of dots.
    scale: u16 = 2,
    tab_width: u16 = 4,
    style: Style = Style.default.withDim(),
    visible_style: Style = Style.default.withReverse(),
    mark_symbol: []const u8 = "◆",
    dragging: bool = false,

    pub const Mark = struct { line: usize, style: Style = Style.default.withFg(.red) };

    /// Lines of the file for each row of the map.
    const step = 4;

    pub fn lineCount(self: Minimap) usize {
        const body = std.mem.trimEnd(u8, self.content, "\n");
        return if (body.len == 0) 0 else std.mem.count(u8, body, "\n") + 1;
    }

    /// The first row of the map on screen. A map that is too long moves along
    /// with the file, so that both reach their end together.
    fn firstRow(self: Minimap, total: usize, height: u16) usize {
        const map = std.math.divCeil(usize, total, step) catch unreachable;
        const hidden = map -| height;
        const range = total -| self.visible;
        if (hidden == 0 or range == 0) return 0;
        return @intCast(@as(u128, @min(self.top, range)) * hidden / range);
    }

    /// A press or a drag puts the lines there in the middle of the screen,
    /// and the wheel scrolls. Both change `top`: scroll the editor to it.
    pub fn handleMouse(self: *Minimap, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty()) return false;
        const total = self.lineCount();
        const last = total -| self.visible;
        if (!self.dragging) {
            if (!area.contains(event.position())) return false;
            if (event.scrolled(self.top, last)) |to| {
                self.top = to;
                return true;
            }
            if (event.isLeft(.press)) {
                self.dragging = true;
            } else if (!event.isLeft(.drag)) {
                return false;
            }
        } else if (!event.isLeft(.drag)) {
            self.dragging = false;
            return event.isLeft(.release);
        }
        if (last == 0) {
            self.top = 0;
            return true;
        }
        const row: usize = @min(@as(usize, event.row -| area.y), area.height - 1);
        const track = @min(total, @as(usize, area.height) * step);
        if (track <= self.visible) {
            const rows_last = @max(@as(usize, area.height - 1), 1);
            self.top = @intCast((@as(u128, row) * last + rows_last / 2) / rows_last);
            return true;
        }
        const travel = track - self.visible;
        const pos = @min((row * step + step / 2) -| self.visible / 2, travel);
        self.top = @intCast((@as(u128, pos) * last + travel / 2) / travel);
        return true;
    }

    pub fn render(self: Minimap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const total = self.lineCount();
        if (total == 0) return;
        const first = self.firstRow(total, area.height);
        var lines = std.mem.splitScalar(u8, self.content, '\n');
        for (0..first * step) |_| _ = lines.next();

        for (0..area.height) |k| {
            const start = (first + k) * step;
            if (start >= total) return;
            const y = area.y + @as(u16, @intCast(k));
            var strips: [step][]const u8 = @splat("");
            for (&strips) |*strip| strip.* = lines.next() orelse "";
            self.renderRow(strips, .init(area.x, y, area.width, 1), buf);
            const shown = start < self.top +| self.visible and start + step > self.top;
            if (shown) buf.restyle(.init(area.x, y, area.width, 1), self.visible_style);
            for (self.marks) |mark| {
                if (mark.line >= start and mark.line < start + step) _ = buf.setString(area.right() - 1, y, self.mark_symbol, 1, mark.style.over(self.style));
            }
        }
    }

    /// Dots of a braille character by column and row, from the top left.
    const bits = [2][step]u8{ .{ 0x01, 0x02, 0x04, 0x40 }, .{ 0x08, 0x10, 0x20, 0x80 } };

    fn renderRow(self: Minimap, strips: [step][]const u8, row: Rect, buf: *Buffer) void {
        var its: [step]Columns = undefined;
        for (&its, strips) |*it, strip| it.* = .{ .it = text.graphemes(strip), .tab_width = @max(self.tab_width, 1) };
        for (0..row.width) |i| {
            var dots: u21 = 0;
            for (&its, 0..) |*it, y| for (0..2) |x| {
                if (it.inked(@max(self.scale, 1))) dots |= bits[x][y];
            };
            var encoded: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(0x2800 + dots, &encoded) catch unreachable;
            _ = buf.setString(row.x + @as(u16, @intCast(i)), row.y, if (dots == 0) " " else encoded[0..n], 1, self.style);
        }
    }

    /// Goes through the columns of a line.
    const Columns = struct {
        it: text.GraphemeIterator,
        tab_width: u16,
        col: usize = 0,
        blank: usize = 0,
        ink: usize = 0,

        /// Whether there is anything in the next `n` columns.
        fn inked(self: *Columns, n: u16) bool {
            var any = false;
            for (0..n) |_| {
                if (self.blank == 0 and self.ink == 0) {
                    const g = self.it.next() orelse return any;
                    if (g.cp == '\t') self.blank = self.tab_width - self.col % self.tab_width else if (g.cp == ' ' or g.cp == '\r') self.blank = 1 else self.ink = @max(g.width, 1);
                }
                self.col += 1;
                if (self.blank > 0) {
                    self.blank -= 1;
                } else {
                    self.ink -= 1;
                    any = true;
                }
            }
            return any;
        }
    };
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the shape of the text" {
    try expectRender(testing.allocator, 4, 2, Minimap{ .content = "aaaaaaaa\n    aaaa\n    aaaa\naaaaaaaa\nbb", .scale = 1 }, "⣉⣉⣿⣿\n⠉");
    try expectRender(testing.allocator, 4, 1, Minimap{ .content = "aa\n\tbb\n", .scale = 1, .marks = &.{.{ .line = 1 }} }, "⠉ ⠒◆");
}

test "a long map moves with the file, and a click moves the file" {
    var map: Minimap = .{ .content = "a\n" ** 100, .visible = 10 };
    const area: Rect = .init(0, 0, 4, 5);
    try testing.expectEqual(0, map.firstRow(100, 5));
    map.top = 90;
    try testing.expectEqual(20, map.firstRow(100, 5));

    // Clicking the top of a scrolled-down minimap moves all the way up.
    try testing.expect(map.handleMouse(.{ .col = 0, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(0, map.top);
    try testing.expect(map.dragging);

    // Dragging (even outside the narrow columns) tracks proportionally, and release ends the drag.
    try testing.expect(map.handleMouse(.{ .col = 20, .row = 2, .button = .left, .action = .drag }, area));
    try testing.expectEqual(45, map.top);
    try testing.expect(map.handleMouse(.{ .col = 20, .row = 1, .button = .left, .action = .drag }, area));
    try testing.expectEqual(9, map.top);
    try testing.expect(map.handleMouse(.{ .col = 20, .row = 1, .button = .left, .action = .release }, area));
    try testing.expect(!map.dragging);

    try testing.expect(map.handleMouse(.{ .col = 0, .row = 0, .button = .none, .action = .scroll_down }, area));
    try testing.expectEqual(12, map.top);
}

test "every size" {
    for (0..5) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        (Minimap{ .content = "ab\n\tcd\n\n拉麵" ** 9, .top = 3, .visible = 4 }).render(buf.area, &buf);
    };
}
