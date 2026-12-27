//! `BigText`: large letters made of blocks, for clocks, titles and numbers.
//!
//! The font has the letters, digits and common marks of ASCII. Small letters
//! look like capitals, and other characters are left blank.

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

pub const BigText = struct {
    content: []const u8,
    /// `half` puts two dots in a cell, and letters are 3 rows high. `full`
    /// uses two cells for a dot, for 5 rows.
    size: enum { half, full } = .half,
    alignment: rich.Alignment = .left,
    style: Style = .{},

    const rows = 5;

    /// Columns of dots a character takes, with the blank one after it.
    fn advance(c: u8) u16 {
        return @intCast(glyph(c)[0].len + 1);
    }

    fn dots(self: BigText) u16 {
        var w: u16 = 0;
        for (self.content) |c| w +|= advance(c);
        return w -| 1;
    }

    pub fn width(self: BigText) u16 {
        return if (self.size == .full) self.dots() *| 2 else self.dots();
    }

    pub fn height(self: BigText) u16 {
        return if (self.size == .full) rows else (rows + 1) / 2;
    }

    pub fn render(self: BigText, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const step: u16 = if (self.size == .full) 2 else 1;
        var x = rich.alignedX(self.alignment, area, self.width());
        for (self.content) |c| {
            const art = glyph(c);
            for (0..art[0].len) |col| {
                if (x >= area.right()) return;
                const w = @min(step, area.right() - x);
                for (0..@min(self.height(), area.height)) |i| {
                    const cell: Rect = .init(x, area.y + @as(u16, @intCast(i)), w, 1);
                    if (self.size == .full) {
                        if (art[i][col] == '#') buf.fill(cell, "█", self.style);
                        continue;
                    }
                    const top = art[i * 2][col] == '#';
                    const bottom = i * 2 + 1 < rows and art[i * 2 + 1][col] == '#';
                    const symbol = if (top and bottom) "█" else if (top) "▀" else if (bottom) "▄" else continue;
                    _ = buf.setCell(cell.x, cell.y, symbol, self.style);
                }
                x += w;
            }
            x +|= step;
        }
    }

    const Glyph = [rows][]const u8;

    fn glyph(c: u8) *const Glyph {
        return &font[if (c < 0x80) std.ascii.toUpper(c) else 0];
    }

    const font: [128]Glyph = blk: {
        @setEvalBranchQuota(20_000);
        var out: [128]Glyph = @splat(@splat("..."));
        for (sheets) |sheet| {
            for (sheet.art, 0..) |line, row| {
                var it = std.mem.splitScalar(u8, line, ' ');
                for (sheet.chars) |c| out[c][row] = it.next().?;
                if (it.next() != null) @compileError("more letters than names");
            }
        }
        break :blk out;
    };

    const Sheet = struct { chars: []const u8, art: Glyph };
    const sheets = [_]Sheet{
        .{ .chars = "ABCDEFGHIJKLM", .art = .{
            ".#. ##. .## ##. ### ### .## #.# ### ..# #.# #.. #...#",
            "#.# #.# #.. #.# #.. #.. #.. #.# .#. ..# #.# #.. ##.##",
            "### ##. #.. #.# ##. ##. #.# ### .#. ..# ##. #.. #.#.#",
            "#.# #.# #.. #.# #.. #.. #.# #.# .#. #.# #.# #.. #...#",
            "#.# ##. .## ##. ### #.. .## #.# ### .#. #.# ### #...#",
        } },
        .{ .chars = "NOPQRSTUVWXYZ", .art = .{
            "#..# .#. ##. .#. ##. .## ### #.# #.# #...# #.# #.# ###",
            "##.# #.# #.# #.# #.# #.. .#. #.# #.# #...# #.# #.# ..#",
            "#.## #.# ##. #.# ##. .#. .#. #.# #.# #.#.# .#. .#. .#.",
            "#..# #.# #.. #.# #.# ..# .#. #.# #.# ##.## #.# .#. #..",
            "#..# .#. #.. .## #.# ##. .#. ### .#. #...# #.# .#. ###",
        } },
        .{ .chars = "0123456789", .art = .{
            "### .#. ### ### #.# ### ### ### ### ###",
            "#.# ##. ..# ..# #.# #.. #.. ..# #.# #.#",
            "#.# .#. ### .## ### ### ### ..# ### ###",
            "#.# .#. #.. ..# ..# ..# #.# ..# #.# ..#",
            "### ### ### ### ..# ### ### ..# ### ###",
        } },
        .{ .chars = ".,:;!?-+=/\\_%()[]<>#*'\"$&", .art = .{
            ". .. . .. # ### ... ... ... ..# #.. ... #.# .# #. ## ## ..# #.. .#.#. ... # #.# .## .#..",
            ". .. # .# # ..# ... .#. ### ..# #.. ... ..# #. .# #. .# .#. .#. ##### #.# # #.# ##. #.#.",
            ". .. . .. # .## ### ### ... .#. .#. ... .#. #. .# #. .# #.. ..# .#.#. .#. . ... .#. .#..",
            ". .# # .# . ... ... .#. ### #.. ..# ... #.. #. .# #. .# .#. .#. ##### #.# . ... .## #.#.",
            "# #. . #. # .#. ... ... ... #.. ..# ### #.# .# #. ## ## ..# #.. .#.#. ... . ... ##. .#.#",
        } },
    };
};

const expectRender = @import("../testing.zig").expectRender;

test "big text in both sizes" {
    const gpa = std.testing.allocator;
    var big: BigText = .{ .content = "1:a" };
    try std.testing.expectEqual(9, big.width());
    try expectRender(gpa, 9, 3, big,
        \\▄█  ▄ ▄▀▄
        \\ █  ▄ █▀█
        \\▀▀▀   ▀ ▀
    );
    big = .{ .content = "7", .size = .full, .alignment = .right };
    try expectRender(gpa, 7, 5, big,
        \\ ██████
        \\     ██
        \\     ██
        \\     ██
        \\     ██
    );
    try expectRender(gpa, 3, 1, big, "███");
    try std.testing.expectEqual(0, (BigText{ .content = "" }).width());
}

test "every printable character has a glyph of five equal rows" {
    for (0x21..0x7f) |c| {
        const art = BigText.glyph(@intCast(c));
        var lit: usize = 0;
        for (art) |line| {
            try std.testing.expectEqual(art[0].len, line.len);
            lit += std.mem.count(u8, line, "#");
        }
        if (std.mem.indexOfScalar(u8, "@^`{|}~", @intCast(c)) == null) try std.testing.expect(lit > 0);
    }
}
