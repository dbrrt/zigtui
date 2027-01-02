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

/// A highlighted byte interval `[start..end)`, such as a protocol header or field.
pub const HexSpan = struct {
    start: usize,
    end: usize,
    style: Style,

    pub fn contains(self: HexSpan, index: usize) bool {
        return index >= self.start and index < self.end;
    }
};

/// A half-open byte selection `[start..end)` for copy or export modes.
pub const HexRange = struct {
    start: usize,
    end: usize,

    pub fn ordered(self: HexRange) HexRange {
        return if (self.start <= self.end) self else .{ .start = self.end, .end = self.start };
    }

    pub fn contains(self: HexRange, index: usize) bool {
        const r = self.ordered();
        return index >= r.start and index < r.end;
    }
};

pub const HexView = struct {
    content: []const u8,
    cursor: usize = 0,
    /// First visible row.
    offset: usize = 0,
    /// Bytes per row. 0 takes 16, or 8 or 4 where that is too wide.
    columns: u16 = 0,
    /// Address of the first byte.
    base: u64 = 0,
    /// Layered byte intervals drawn in order under the cursor.
    spans: []const HexSpan = &.{},
    /// Active copy/selection range, if any.
    selection: ?HexRange = null,
    focused: bool = true,
    style: Style = .{},
    offset_style: Style = Style.default.withDim(),
    /// Zero bytes, and those that are not text.
    muted_style: Style = Style.default.withDim(),
    selection_style: Style = Style.default.withFg(.black).withBg(.yellow).withUnderline(),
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

    /// Byte offset at screen cell `(x, y)` in either the hex or text column.
    pub fn byteAt(self: HexView, area: Rect, x: u16, y: u16) ?usize {
        const pos: geometry.Position = .{ .x = x, .y = y };
        if (!area.contains(pos)) return null;
        const row = self.view(area).rowAt(area, pos) orelse return null;
        const row_start = row *| @as(usize, self.perRow(area));
        if (row_start >= self.content.len) return null;
        const n = self.perRow(area);
        const limit = @min(@as(usize, n), self.content.len - row_start);
        const col: u32 = x - area.x;
        for (0..limit) |i| {
            const idx: u32 = @intCast(i);
            const hex = hexStart(idx);
            if (col != textStart(n) + idx and (col < hex or col > hex + 1)) continue;
            return row_start + i;
        }
        return null;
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
        if (self.byteAt(area, event.col, event.row)) |at| {
            self.cursor = at;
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
            for (self.content[start..@min(start +| n, self.content.len)], 0..) |byte, i| {
                const at = start + i;
                const printable = byte >= 0x20 and byte < 0x7f;
                var st = if (printable) self.style else self.muted_style.over(self.style);
                for (self.spans) |span| {
                    if (span.contains(at)) st = span.style.over(st);
                }
                if (self.selection) |sel| {
                    if (sel.contains(at)) st = self.selection_style.over(st);
                }
                if (at == self.cursor) st = self.cursor_style.over(st);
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

test "hex view highlights layered spans, selection, and hit-tests byteAt" {
    const testing = std.testing;
    const area: Rect = .init(0, 0, 45, 2);
    const spans = [_]HexSpan{
        .{ .start = 0, .end = 4, .style = Style.default.withFg(.cyan) },
        .{ .start = 1, .end = 3, .style = Style.default.withFg(.magenta).withBold() },
    };
    const hex: HexView = .{
        .content = "ABCDEFGH1234",
        .cursor = 2,
        .spans = &spans,
        .selection = .{ .start = 5, .end = 3 },
    };
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    hex.render(area, &buf);
    // Byte 0: outer span only.
    try testing.expectEqual(style_mod.Color.cyan, buf.getCell(10, 0).style.fg);
    // Byte 1: inner span overrides outer span.
    try testing.expectEqual(style_mod.Color.magenta, buf.getCell(13, 0).style.fg);
    try testing.expect(buf.getCell(13, 0).style.mods.bold);
    // Byte 2: cursor reverses on top of inner span.
    try testing.expect(buf.getCell(16, 0).style.mods.reverse);
    // Byte 4: reversed selection range [3..5) applies selection_style.
    try testing.expect(buf.getCell(22, 0).style.mods.underline);
    // byteAt hit-testing in hex and text columns.
    try testing.expectEqual(@as(?usize, 1), hex.byteAt(area, 13, 0));
    try testing.expectEqual(@as(?usize, 9), hex.byteAt(area, 36, 1));
    try testing.expectEqual(@as(?usize, null), hex.byteAt(area, 2, 0));
}
