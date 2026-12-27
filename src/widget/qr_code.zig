//! `QrCode`: text as a QR code, small enough for a terminal.
//!
//! It makes codes of versions 1 to 10, for up to 271 bytes.

const pixels = @import("../pixels.zig");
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

pub const QrCode = struct {
    /// Side length in modules, without the margin.
    size: u16,
    modules: Bits = .initEmpty(),
    /// Light modules around it. Scanners like 4, but 2 mostly do.
    margin: u16 = 2,

    /// How much of the code can be damaged: about 7, 15, 25 or 30 percent.
    pub const Level = enum { low, medium, quartile, high };

    const max_version = 10;
    const max_size = 17 + 4 * max_version;
    const max_codewords = 346;
    const Bits = std.StaticBitSet(max_size * max_size);

    /// Per version: codewords in all, and per level the error correction
    /// codewords of a block and the number of blocks.
    const totals = [max_version]u16{ 26, 44, 70, 100, 134, 172, 196, 242, 292, 346 };
    const correction = [4][max_version]u8{
        .{ 7, 10, 15, 20, 26, 18, 20, 24, 30, 18 },
        .{ 10, 16, 26, 18, 24, 16, 18, 22, 22, 26 },
        .{ 13, 22, 18, 26, 18, 24, 18, 22, 20, 24 },
        .{ 17, 28, 22, 16, 22, 28, 26, 26, 24, 28 },
    };
    const blocks = [4][max_version]u8{
        .{ 1, 1, 1, 1, 1, 2, 2, 2, 2, 4 },
        .{ 1, 1, 1, 2, 2, 4, 4, 4, 5, 5 },
        .{ 1, 1, 2, 2, 4, 4, 6, 6, 8, 8 },
        .{ 1, 1, 2, 4, 4, 4, 5, 6, 8, 8 },
    };

    /// Works out the code. Do it when the text changes, not on every frame.
    pub fn init(content: []const u8, level: Level) error{TextTooLong}!QrCode {
        return encode(content, level, null);
    }

    fn encode(content: []const u8, level: Level, forced_mask: ?u3) error{TextTooLong}!QrCode {
        const l = @intFromEnum(level);
        const version: usize = for (1..max_version + 1) |v| {
            const capacity = dataLength(v, l);
            const header: usize = if (v < 10) 12 else 20;
            if (header + content.len * 8 <= capacity * 8) break v;
        } else return error.TextTooLong;

        var data: [max_codewords]u8 = @splat(0);
        const capacity = dataLength(version, l);
        var writer: BitWriter = .{ .bytes = &data };
        writer.put(4, 4); // byte mode
        writer.put(@intCast(content.len), if (version < 10) 8 else 16);
        for (content) |byte| writer.put(byte, 8);
        writer.put(0, @intCast(@min(4, capacity * 8 - writer.at)));
        writer.at = (writer.at + 7) / 8 * 8;
        var pad: u8 = 0xec;
        while (writer.at < capacity * 8) : (pad ^= 0xec ^ 0x11) writer.put(pad, 8);

        var codewords: [max_codewords]u8 = undefined;
        interleave(data[0..capacity], version, l, &codewords);

        var self: QrCode = .{ .size = @intCast(17 + 4 * version) };
        var fixed: Bits = .initEmpty();
        self.drawPatterns(version, &fixed);
        self.drawCodewords(codewords[0..totals[version - 1]], &fixed);

        var best: u3 = forced_mask orelse 0;
        if (forced_mask == null) {
            var lowest: u32 = std.math.maxInt(u32);
            for (0..8) |m| {
                var candidate = self;
                candidate.applyMask(@intCast(m), &fixed);
                candidate.drawFormat(level, @intCast(m), &fixed);
                const score = candidate.penalty();
                if (score >= lowest) continue;
                lowest = score;
                best = @intCast(m);
            }
        }
        self.applyMask(best, &fixed);
        self.drawFormat(level, best, &fixed);
        return self;
    }

    fn dataLength(version: usize, l: usize) usize {
        return totals[version - 1] - @as(usize, correction[l][version - 1]) * blocks[l][version - 1];
    }

    const BitWriter = struct {
        bytes: []u8,
        at: usize = 0,

        fn put(self: *BitWriter, value: u32, count: u6) void {
            for (0..count) |i| {
                const bit: u8 = @intCast(value >> @intCast(count - 1 - i) & 1);
                self.bytes[self.at / 8] |= bit << @intCast(7 - self.at % 8);
                self.at += 1;
            }
        }
    };

    /// Multiplies in the field that the error correction works in.
    fn multiply(a: u8, b: u8) u8 {
        var z: u16 = 0;
        for (0..8) |i| {
            z = (z << 1) ^ ((z >> 7) * 0x11d);
            z ^= @as(u16, b >> @intCast(7 - i) & 1) * a;
        }
        return @intCast(z & 0xff);
    }

    /// Splits the data into blocks, adds the error correction of each, and
    /// mixes them.
    fn interleave(data: []const u8, version: usize, l: usize, out: *[max_codewords]u8) void {
        const n: usize = blocks[l][version - 1];
        const ecc: usize = correction[l][version - 1];
        const total: usize = totals[version - 1];
        const n_short = n - total % n;
        const short = total / n - ecc;

        var divisor: [30]u8 = @splat(0);
        divisor[ecc - 1] = 1;
        var root: u8 = 1;
        for (0..ecc) |_| {
            for (0..ecc) |j| {
                divisor[j] = multiply(divisor[j], root);
                if (j + 1 < ecc) divisor[j] ^= divisor[j + 1];
            }
            root = multiply(root, 2);
        }

        var start: usize = 0;
        for (0..n) |b| {
            const len = short + @intFromBool(b >= n_short);
            const block = data[start..][0..len];
            start += len;
            var rest: [30]u8 = @splat(0);
            for (block, 0..) |byte, i| {
                const factor = byte ^ rest[0];
                std.mem.copyForwards(u8, rest[0 .. ecc - 1], rest[1..ecc]);
                rest[ecc - 1] = 0;
                for (rest[0..ecc], divisor[0..ecc]) |*r, d| r.* ^= multiply(d, factor);
                // The last byte of the long blocks comes after all others.
                const at = if (i < short) i * n + b else short * n + b - n_short;
                out[at] = byte;
            }
            for (rest[0..ecc], 0..) |byte, i| out[data.len + i * n + b] = byte;
        }
    }

    pub fn isDark(self: *const QrCode, x: usize, y: usize) bool {
        return x < self.size and y < self.size and self.modules.isSet(y * max_size + x);
    }

    fn set(self: *QrCode, x: usize, y: usize, dark: bool, fixed: *Bits) void {
        self.modules.setValue(y * max_size + x, dark);
        fixed.set(y * max_size + x);
    }

    fn drawPatterns(self: *QrCode, version: usize, fixed: *Bits) void {
        const n: usize = self.size;
        for (0..n) |i| {
            self.set(6, i, i % 2 == 0, fixed);
            self.set(i, 6, i % 2 == 0, fixed);
        }
        // The three large squares, with the light line around them.
        for ([_][2]usize{ .{ 3, 3 }, .{ n - 4, 3 }, .{ 3, n - 4 } }) |center| {
            for (0..9) |dy| for (0..9) |dx| {
                const x = center[0] + dx;
                const y = center[1] + dy;
                if (x < 4 or y < 4 or x - 4 >= n or y - 4 >= n) continue;
                const ring = @max(@max(dx, 4) - @min(dx, 4), @max(dy, 4) - @min(dy, 4));
                self.set(x - 4, y - 4, ring != 2 and ring != 4, fixed);
            };
        }
        // The small ones, evenly spaced except in the corners taken above.
        if (version > 1) {
            const count = version / 7 + 2;
            const step = (version * 8 + count * 3 + 5) / (count * 4 - 4) * 2;
            for (0..count) |i| for (0..count) |j| {
                if ((i == 0 and j == 0) or (i == 0 and j == count - 1) or (i == count - 1 and j == 0)) continue;
                const cx = if (i == 0) 6 else n - 7 - (count - 1 - i) * step;
                const cy = if (j == 0) 6 else n - 7 - (count - 1 - j) * step;
                for (0..5) |dy| for (0..5) |dx| {
                    const ring = @max(@max(dx, 2) - @min(dx, 2), @max(dy, 2) - @min(dy, 2));
                    self.set(cx + dx - 2, cy + dy - 2, ring != 1, fixed);
                };
            };
        }
        // Keeps the place of the format free. The mask is not known yet.
        self.drawFormat(.low, 0, fixed);
        if (version >= 7) {
            var rest: u32 = @intCast(version);
            for (0..12) |_| rest = (rest << 1) ^ ((rest >> 11) * 0x1f25);
            const bits = @as(u32, @intCast(version)) << 12 | rest;
            for (0..18) |i| {
                const dark = bits >> @intCast(i) & 1 == 1;
                self.set(n - 11 + i % 3, i / 3, dark, fixed);
                self.set(i / 3, n - 11 + i % 3, dark, fixed);
            }
        }
    }

    fn drawFormat(self: *QrCode, level: Level, mask: u3, fixed: *Bits) void {
        const code: u32 = switch (level) {
            .low => 1,
            .medium => 0,
            .quartile => 3,
            .high => 2,
        };
        const data = code << 3 | mask;
        var rest = data;
        for (0..10) |_| rest = (rest << 1) ^ ((rest >> 9) * 0x537);
        const bits = (data << 10 | rest) ^ 0x5412;
        const n: usize = self.size;
        for (0..15) |i| {
            const dark = bits >> @intCast(i) & 1 == 1;
            // Around the top left square, stepping over the timing lines.
            if (i < 6) self.set(8, i, dark, fixed) else if (i < 8) self.set(8, i + 1, dark, fixed) else if (i == 8) self.set(7, 8, dark, fixed) else self.set(14 - i, 8, dark, fixed);
            if (i < 8) self.set(n - 1 - i, 8, dark, fixed) else self.set(8, n - 15 + i, dark, fixed);
        }
        self.set(8, n - 8, true, fixed);
    }

    /// Fills the free modules in pairs of columns, up and down from the
    /// right.
    fn drawCodewords(self: *QrCode, codewords: []const u8, fixed: *const Bits) void {
        const n: usize = self.size;
        var i: usize = 0;
        var right = n - 1;
        while (true) : (right -= 2) {
            if (right == 6) right = 5;
            for (0..n) |step| {
                const y = if ((right + 1) & 2 == 0) n - 1 - step else step;
                for (0..2) |j| {
                    const at = y * max_size + right - j;
                    if (fixed.isSet(at) or i >= codewords.len * 8) continue;
                    self.modules.setValue(at, codewords[i / 8] >> @intCast(7 - i % 8) & 1 == 1);
                    i += 1;
                }
            }
            if (right < 2) return;
        }
    }

    fn applyMask(self: *QrCode, mask: u3, fixed: *const Bits) void {
        for (0..self.size) |y| for (0..self.size) |x| {
            const at = y * max_size + x;
            if (fixed.isSet(at)) continue;
            const flip = switch (mask) {
                0 => (x + y) % 2 == 0,
                1 => y % 2 == 0,
                2 => x % 3 == 0,
                3 => (x + y) % 3 == 0,
                4 => (x / 3 + y / 2) % 2 == 0,
                5 => x * y % 2 + x * y % 3 == 0,
                6 => (x * y % 2 + x * y % 3) % 2 == 0,
                7 => ((x + y) % 2 + x * y % 3) % 2 == 0,
            };
            if (flip) self.modules.toggle(at);
        };
    }

    /// How hard the pattern is to read, by the rules of the standard.
    fn penalty(self: *const QrCode) u32 {
        const n: usize = self.size;
        var score: u32 = 0;
        var dark: u32 = 0;
        for ([_]bool{ false, true }) |down| {
            for (0..n) |a| {
                var run: u32 = 0;
                var last = false;
                var seen: u16 = 0;
                for (0..n) |b| {
                    const here = if (down) self.isDark(a, b) else self.isDark(b, a);
                    run = if (b > 0 and here == last) run + 1 else 1;
                    last = here;
                    if (run == 5) score += 3;
                    if (run > 5) score += 1;
                    // Looks like one of the large squares.
                    seen = (seen << 1 | @intFromBool(here)) & 0x7ff;
                    if (b >= 10 and (seen == 0b00001011101 or seen == 0b10111010000)) score += 40;
                    if (!down) dark += @intFromBool(here);
                }
            }
        }
        for (0..n - 1) |y| for (0..n - 1) |x| {
            const here = self.isDark(x, y);
            if (here == self.isDark(x + 1, y) and here == self.isDark(x, y + 1) and here == self.isDark(x + 1, y + 1)) score += 3;
        };
        const all: u32 = @intCast(n * n);
        const off = @max(dark * 20, all * 10) - @min(dark * 20, all * 10);
        return score + off / all * 10;
    }

    /// Columns it takes. It is half as many rows.
    pub fn width(self: QrCode) u16 {
        return self.size + self.margin * 2;
    }

    pub fn height(self: QrCode) u16 {
        return (self.width() + 1) / 2;
    }

    /// Draws the code in the middle of the area, always dark on light. A part
    /// of a code cannot be read, so nothing is drawn where it does not fit.
    pub fn render(self: QrCode, area: Rect, buf: *Buffer) void {
        if (area.width < self.width() or area.height < self.height()) return;
        const left = area.x + (area.width - self.width()) / 2;
        const top = area.y + (area.height - self.height()) / 2;
        const black: style_mod.Color = .{ .rgb = .{ .r = 0, .g = 0, .b = 0 } };
        const white: style_mod.Color = .{ .rgb = .{ .r = 255, .g = 255, .b = 255 } };
        for (0..self.height()) |row| {
            for (0..self.width()) |x| {
                var pair: [2]style_mod.Color = .{ white, white };
                for (&pair, 0..) |*color, half| {
                    const y = row * 2 + half;
                    if (x >= self.margin and y >= self.margin and self.isDark(x - self.margin, y - self.margin)) color.* = black;
                }
                pixels.draw(buf, left + @as(u16, @intCast(x)), top + @as(u16, @intCast(row)), pair[0], pair[1]);
            }
        }
    }
};

const testing = std.testing;

/// Which of the masks gives this code, or null.
fn sameAs(content: []const u8, level: QrCode.Level, rows: []const []const u8) !?u3 {
    next: for (0..8) |mask| {
        const code = try QrCode.encode(content, level, @intCast(mask));
        if (code.size != rows.len) return null;
        for (rows, 0..) |row, y| for (row, 0..) |c, x| {
            if ((c == '#') != code.isDark(x, y)) continue :next;
        };
        return @intCast(mask);
    }
    return null;
}

test "a code is the same as that of another encoder" {
    // qrencode -8 -l L -m 0 -t ASCII "zigtui"
    const rows = [_][]const u8{
        "#######...#.#.#######",
        "#.....#.....#.#.....#",
        "#.###.#.#.#...#.###.#",
        "#.###.#.....#.#.###.#",
        "#.###.#..#.##.#.###.#",
        "#.....#..###..#.....#",
        "#######.#.#.#.#######",
        "........#.#..........",
        "###.#####.#.###...#..",
        ".....#..#.##.#.#.####",
        "..###.#.##.#.###.####",
        "#.#.##..######.##..##",
        "....###....#.###.....",
        "........#.....##....#",
        "#######.##..#...##.##",
        "#.....#.#.#...#....##",
        "#.###.#.#.#.#.#..#.##",
        "#.###.#..#.#.#.##..#.",
        "#.###.#.#..#.####.#.#",
        "#.....#.#..###.....#.",
        "#######.#.##.#####.##",
    };
    try testing.expect(try sameAs("zigtui", .low, &rows) != null);
}

test "size, length and drawing" {
    const small: QrCode = try .init("hi", .medium);
    try testing.expectEqual(21, small.size);
    const long: [271]u8 = @splat('x');
    try testing.expectEqual(57, (try QrCode.init(&long, .low)).size);
    try testing.expectError(error.TextTooLong, QrCode.init(&long, .medium));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 25, 13));
    defer buf.deinit();
    small.render(.init(0, 0, 24, 13), &buf);
    try testing.expectEqualStrings(" ", buf.getCell(4, 4).bytes());
    small.render(buf.area, &buf);
    try testing.expectEqualStrings("█", buf.getCell(0, 0).bytes());
    try testing.expectEqual(0, buf.getCell(2, 1).style.fg.rgb.r);
}
