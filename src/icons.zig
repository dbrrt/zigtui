//! `Icon`: terminal icons rasterized onto an `8×8` sub-cell braille grid
//! (`4×2` cells, visually square in monospace fonts and universally supported
//! in BMP Unicode `U+2800..U+28FF`), with single-column Unicode and plain
//! ASCII fallbacks when space is tight.

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const style_mod = @import("style.zig");
const symbols = @import("symbols.zig");
const text = @import("text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Size = geometry.Size;
const Style = style_mod.Style;

/// Cell size of a multi-cell icon tile.
pub const tile_size: Size = .{ .width = 4, .height = 2 };

pub const Bitmap = [8]*const [8:0]u8;

pub const Icon = enum {
    files,
    folder,
    folder_open,
    search,
    layers,
    list,
    outline,
    extensions,
    git,
    play,
    terminal,
    settings,
    sliders,
    chart,
    info,
    warning,
    check,
    close,
    lock,

    /// `8×8` sub-cell bitmap (`'#'` = lit, `'.'` = background).
    pub fn bitmap(self: Icon) Bitmap {
        return switch (self) {
            .files => .{
                "..#####.",
                "..#...##",
                "###....#",
                "#.#....#",
                "#.#....#",
                "#.######",
                "#.....#.",
                "#######.",
            },
            .folder => .{
                ".####...",
                "##..####",
                "########",
                "#......#",
                "#......#",
                "#......#",
                "#......#",
                "########",
            },
            .folder_open => .{
                ".####...",
                "##..###.",
                "#.......",
                "#.######",
                "##.....#",
                "#.....#.",
                "#....#..",
                "######..",
            },
            .search => .{
                ".####...",
                "##..##..",
                "#....#..",
                "#....#..",
                "##..##..",
                ".######.",
                ".....###",
                "......##",
            },
            .layers => .{
                "...##...",
                ".##..##.",
                "##....##",
                ".##..##.",
                "...##...",
                "##....##",
                ".##..##.",
                "...##...",
            },
            .list => .{
                "##.#####",
                "##......",
                "........",
                "##.#####",
                "##......",
                "........",
                "##.#####",
                "##......",
            },
            .outline => .{
                "##.#####",
                "##......",
                ".#......",
                ".###.###",
                ".#......",
                ".#......",
                ".###.###",
                "........",
            },
            .extensions => .{
                "###..###",
                "###..###",
                "###..###",
                "........",
                "###.###.",
                "###.###.",
                "###.###.",
                "........",
            },
            .git => .{
                "##...##.",
                "##...##.",
                ".#....#.",
                ".#..###.",
                ".####...",
                ".#......",
                "##......",
                "##......",
            },
            .play => .{
                ".#......",
                ".###....",
                ".#####..",
                ".#######",
                ".#######",
                ".#####..",
                ".###....",
                ".#......",
            },
            .terminal => .{
                "##......",
                ".##.....",
                "..##....",
                "...##...",
                "..##....",
                ".##.....",
                "##..####",
                "....####",
            },
            .settings => .{
                "...##...",
                ".#.##.#.",
                "..####..",
                "###..###",
                "###..###",
                "..####..",
                ".#.##.#.",
                "...##...",
            },
            .sliders => .{
                "..##....",
                "########",
                "..##....",
                "........",
                ".....##.",
                "########",
                ".....##.",
                "........",
            },
            .chart => .{
                "...##...",
                "...##...",
                "...##.##",
                "...##.##",
                "##.##.##",
                "##.##.##",
                "##.##.##",
                "########",
            },
            .info => .{
                "...##...",
                "...##...",
                "........",
                "..###...",
                "...##...",
                "...##...",
                "...##...",
                "..####..",
            },
            .warning => .{
                "...##...",
                "..####..",
                "..####..",
                ".##..##.",
                ".##..##.",
                ".######.",
                "###..###",
                "########",
            },
            .check => .{
                ".......#",
                "......##",
                ".....##.",
                "#...##..",
                "##.##...",
                ".###....",
                "..#.....",
                "........",
            },
            .close => .{
                "##....##",
                ".##..##.",
                "..####..",
                "...##...",
                "...##...",
                "..####..",
                ".##..##.",
                "##....##",
            },
            .lock => .{
                "..####..",
                ".#....#.",
                ".#....#.",
                ".#....#.",
                "########",
                "###..###",
                "###..###",
                "########",
            },
        };
    }

    /// Two rows of four terminal columns each.
    pub fn tile(self: Icon) [2][]const u8 {
        return tiles[@intFromEnum(self)];
    }

    /// Single-column fallback when a `4×2` tile does not fit.
    pub fn glyph(self: Icon) []const u8 {
        return switch (self) {
            .files => "□",
            .folder => "▸",
            .folder_open => "▾",
            .search => "○",
            .layers => "═",
            .list => "•",
            .outline => "◆",
            .extensions => "■",
            .git => "●",
            .play => "▶",
            .terminal => "▸",
            .settings => "●",
            .sliders => "┼",
            .chart => "▄",
            .info => "•",
            .warning => "▲",
            .check => "✓",
            .close => "×",
            .lock => "■",
        };
    }

    /// Single-column plain ASCII fallback.
    pub fn ascii(self: Icon) []const u8 {
        return switch (self) {
            .files => "F",
            .folder, .folder_open => "D",
            .search => "/",
            .layers => "=",
            .list => "*",
            .outline => "*",
            .extensions => "#",
            .git => "*",
            .play => ">",
            .terminal => ">",
            .settings => "*",
            .sliders => "+",
            .chart => "=",
            .info => "i",
            .warning => "!",
            .check => "v",
            .close => "x",
            .lock => "#",
        };
    }

    /// Draws the centered `4×2` tile when `area` fits it, or the centered
    /// single-column `glyph` otherwise.
    pub fn draw(self: Icon, area: Rect, style: Style, buf: *Buffer) void {
        if (area.isEmpty()) return;
        if (area.width >= tile_size.width and area.height >= tile_size.height) {
            const x = area.x + (area.width - tile_size.width) / 2;
            const y = area.y + (area.height - tile_size.height) / 2;
            const rows_art = self.tile();
            _ = buf.setString(x, y, rows_art[0], tile_size.width, style);
            _ = buf.setString(x, y + 1, rows_art[1], tile_size.width, style);
        } else {
            const x = area.x + (area.width - 1) / 2;
            const y = area.y + (area.height - 1) / 2;
            _ = buf.setCell(x, y, self.glyph(), style);
        }
    }

    pub fn render(self: Icon, area: Rect, buf: *Buffer) void {
        self.draw(area, .{}, buf);
    }
};

fn dotBit(dx: usize, dy: usize) u3 {
    return switch (dy) {
        0 => if (dx == 0) 0 else 3,
        1 => if (dx == 0) 1 else 4,
        2 => if (dx == 0) 2 else 5,
        3 => if (dx == 0) 6 else 7,
        else => unreachable,
    };
}

fn compileTile(comptime art: Bitmap) [2][]const u8 {
    comptime {
        var rows_out: [2][]const u8 = undefined;
        for (0..2) |cy| {
            var line: []const u8 = "";
            for (0..4) |cx| {
                var mask: u8 = 0;
                for (0..4) |dy| {
                    for (0..2) |dx| {
                        const ch = art[cy * 4 + dy][cx * 2 + dx];
                        if (ch == '#') {
                            mask |= @as(u8, 1) << dotBit(dx, dy);
                        } else if (ch != '.') {
                            @compileError("icon bitmap cell must be '#' or '.'");
                        }
                    }
                }
                if (mask == 0) {
                    line = line ++ " ";
                } else {
                    var utf8: [3]u8 = undefined;
                    const len = std.unicode.utf8Encode(0x2800 + @as(u21, mask), &utf8) catch unreachable;
                    const copy: [len]u8 = utf8[0..len].*;
                    line = line ++ &copy;
                }
            }
            rows_out[cy] = line;
        }
        return rows_out;
    }
}

const tiles: [std.enums.values(Icon).len][2][]const u8 = blk: {
    @setEvalBranchQuota(20_000);
    const values = std.enums.values(Icon);
    var out: [values.len][2][]const u8 = undefined;
    for (values, 0..) |icon, i| {
        out[i] = compileTile(icon.bitmap());
    }
    break :blk out;
};

const testing = std.testing;
const expectRender = @import("testing.zig").expectRender;

fn expectPortableCells(str: []const u8) !void {
    var i: usize = 0;
    while (i < str.len) {
        const len = try std.unicode.utf8ByteSequenceLength(str[i]);
        const seq = str[i .. i + len];
        const cp = try std.unicode.utf8Decode(seq);
        try testing.expectEqual(@as(u2, 1), text.charWidth(cp));
        if (len == 1) {
            try testing.expect(std.ascii.isPrint(seq[0]));
        } else {
            try testing.expect(symbols.toAscii(seq) != null);
        }
        i += len;
    }
}

test "every icon has 4x2 portable braille tiles and 1-cell fallbacks" {
    for (std.enums.values(Icon)) |icon| {
        try testing.expectEqual(@as(u16, 1), text.width(icon.glyph()));
        try expectPortableCells(icon.glyph());

        try testing.expectEqual(@as(usize, 1), icon.ascii().len);
        try testing.expect(std.ascii.isPrint(icon.ascii()[0]));

        for (icon.tile()) |row| {
            try testing.expectEqual(tile_size.width, text.width(row));
            try expectPortableCells(row);
        }
    }
}

test "Icon.render switches between 4x2 tile and 1-cell glyph" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 6, 2));
    defer buf.deinit();
    Icon.search.render(buf.area, &buf);
    const search_tile = Icon.search.tile();
    try testing.expectEqualStrings(" ", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(5, 0).bytes());
    var expected_0 = try Buffer.init(testing.allocator, .init(0, 0, 4, 2));
    defer expected_0.deinit();
    _ = expected_0.setString(0, 0, search_tile[0], 4, .{});
    _ = expected_0.setString(0, 1, search_tile[1], 4, .{});
    for (0..2) |y| {
        for (0..4) |x| {
            try testing.expectEqualStrings(
                expected_0.getCell(@intCast(x), @intCast(y)).bytes(),
                buf.getCell(@intCast(x + 1), @intCast(y)).bytes(),
            );
        }
    }

    try expectRender(testing.allocator, 3, 1, Icon.search, " ○ ");
    try expectRender(testing.allocator, 0, 0, Icon.search, "");
}
