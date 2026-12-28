//! `HexView`: bytes in hexadecimal and as text, with one cursor in both.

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

pub const HexView = struct {
    content: []const u8,
    cursor: usize = 0,
    /// First visible row.
    offset: usize = 0,
    /// Bytes per row. 0 takes 16, or 8 or 4 where that is too wide.
    columns: u16 = 0,
    /// Address of the first byte.
    base: u64 = 0,
    focused: bool = true,
    style: Style = .{},
    offset_style: Style = Style.default.withDim(),
    /// Zero bytes, and those that are not text.
    muted_style: Style = Style.default.withDim(),
    cursor_style: Style = Style.default.withReverse(),

    /// Columns before the first byte.
    const lead = 10;

    fn perRow(self: HexView, area: Rect) u16 {
        if (self.columns > 0) return self.columns;
        for ([_]u16{ 16, 8 }) |n| if (rowWidth(n) <= area.width) return n;
        return 4;
    }

    fn rowWidth(n: u16) u32 {
        return textStart(n) + n;
    }

    /// Column of byte `i`, with a gap every 8.
    fn hexStart(i: u32) u32 {
        return lead + i * 3 + i / 8;
    }

    fn textStart(n: u32) u32 {
        return hexStart(n - 1) + 4;
    }

    fn view(self: HexView, area: Rect) Viewport {
        return .{ .total = std.math.divCeil(usize, self.content.len, self.perRow(area)) catch unreachable, .height = area.height, .offset = self.offset };
    }

    pub fn scrollToCursor(self: *HexView, area: Rect) void {
        self.offset = self.view(area).reveal(self.cursor / self.perRow(area));
    }

    /// Arrows and paging move the cursor, Home and End go to the ends of the
    /// row, and with Ctrl to those of the content. Returns whether the key
    /// was consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *HexView, key: Key, area: Rect) bool {
        if (!self.focused or self.content.len == 0 or key.mods.alt) return false;
        const last = self.content.len - 1;
        const n: usize = self.perRow(area);
        const page = n * @max(area.height, 1);
        const row = self.cursor / n * n;
        if (key.mods.ctrl and key.code != .home and key.code != .end) return false;
        self.cursor = switch (key.code) {
            .left => self.cursor -| 1,
            .right => @min(self.cursor +| 1, last),
            .up => if (self.cursor >= n) self.cursor - n else self.cursor,
            .down => if (self.cursor +| n <= last) self.cursor + n else self.cursor,
            .page_up => if (self.cursor >= page) self.cursor - page else self.cursor % n,
            .page_down => @min(self.cursor +| page, last),
            .home => if (key.mods.ctrl) 0 else row,
            .end => if (key.mods.ctrl) last else @min(row +| (n - 1), last),
            else => return false,
        };
        self.scrollToCursor(area);
        return true;
    }

    /// A left press on a byte, in either column, moves the cursor there, and
    /// the wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *HexView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const window = self.view(area);
        if (event.scrolled(self.offset, window.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press) and !event.isLeft(.drag)) return false;
        const row = window.rowAt(area, event.position()) orelse return false;
        const n = self.perRow(area);
        const col = event.col - area.x;
        for (0..n) |i| {
            const hex = hexStart(@intCast(i));
            if (col != textStart(n) + i and (col < hex or col > hex + 1)) continue;
            const at = row * n + i;
            if (at < self.content.len) self.cursor = at;
            return true;
        }
        return false;
    }

    pub fn render(self: HexView, area: Rect, buf: *Buffer) void {
        const n = self.perRow(area);
        for (0..area.height) |r| {
            const start = (self.offset +| r) *| n;
            if (start >= self.content.len) return;
            const y = area.y + @as(u16, @intCast(r));
            var digits: [16]u8 = undefined;
            const address = std.fmt.bufPrint(&digits, "{x:0>8}", .{self.base +% start}) catch unreachable;
            _ = buf.setString(area.x, y, address[address.len - 8 ..], area.width, self.offset_style);
            for (self.content[start..@min(start + n, self.content.len)], 0..) |byte, i| {
                const printable = byte >= 0x20 and byte < 0x7f;
                var st = if (printable) self.style else self.muted_style.over(self.style);
                if (start + i == self.cursor) st = self.cursor_style.over(st);
                const hex = std.fmt.bufPrint(&digits, "{x:0>2}", .{byte}) catch unreachable;
                put(buf, area, y, hexStart(@intCast(i)), hex, st);
                put(buf, area, y, textStart(n) + @as(u32, @intCast(i)), if (printable) &.{byte} else "·", st);
            }
        }
    }

    fn put(buf: *Buffer, area: Rect, y: u16, col: u32, s: []const u8, st: Style) void {
        if (col >= area.width) return;
        const x: u16 = @intCast(col);
        _ = buf.setString(area.x + x, y, s, area.width - x, st);
    }
};

test "bytes in both columns, with a linked cursor" {
    const testing = std.testing;
    var hex: HexView = .{ .content = "Ramen\x00\xff 12 and tea", .base = 0x100 };
    const area: Rect = .init(0, 0, 45, 3);
    try @import("../testing.zig").expectRender(testing.allocator, 45, 3, hex,
        \\00000100  52 61 6d 65 6e 00 ff 20  Ramen··
        \\00000108  31 32 20 61 6e 64 20 74  12 and t
        \\00000110  65 61                    ea
    );
    try testing.expect(hex.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(8, hex.cursor);
    _ = hex.handleKey(.{ .code = .end, .mods = .{ .ctrl = true } }, .init(0, 0, 45, 1));
    try testing.expectEqual(17, hex.cursor);
    try testing.expectEqual(2, hex.offset);
    hex.offset = 0;
    try testing.expect(hex.handleMouse(.{ .col = 13, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(1, hex.cursor);
    try testing.expect(hex.handleMouse(.{ .col = 38, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(11, hex.cursor);
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    hex.render(area, &buf);
    try testing.expect(buf.getCell(19, 1).style.mods.reverse and buf.getCell(38, 1).style.mods.reverse);
    (HexView{ .content = "" }).render(area, &buf);
    (HexView{ .content = "abc" }).render(.init(0, 0, 3, 1), &buf);
}
