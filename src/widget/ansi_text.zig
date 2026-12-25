//! `AnsiText`: program output, drawn with the colors it was written in.
//!
//! `Paragraph` styles its whole content at once and draws escape sequences
//! as text. This widget applies SGR sequences (`ESC [ ... m`), drops every
//! other control sequence, and wraps at the column. Use it for logs and
//! captured command output.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const AnsiText = struct {
    content: []const u8,
    /// Style of text no sequence has colored, and what a reset returns to.
    style: Style = .{},
    /// Continue long lines on the next row instead of clipping them.
    wrap: bool = true,
    /// First visible row, counted after wrapping.
    scroll: usize = 0,

    pub fn render(self: AnsiText, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var it: Iterator = .init(self, area.width);
        while (it.next()) |glyph| {
            if (glyph.row < self.scroll) continue;
            const y = glyph.row - self.scroll;
            if (y >= area.height) return;
            _ = buf.setCell(area.x + glyph.col, area.y + @as(u16, @intCast(y)), glyph.bytes, glyph.style);
        }
    }

    /// Rows the content takes at this width. A final newline does not
    /// start another row.
    pub fn lineCount(self: AnsiText, width: u16) usize {
        if (self.content.len == 0 or width == 0) return 0;
        var it: Iterator = .init(self, width);
        while (it.next()) |_| {}
        return it.row + @intFromBool(self.content[self.content.len - 1] != '\n');
    }
};

const Glyph = struct { row: usize, col: u16, bytes: []const u8, style: Style };

const Iterator = struct {
    content: []const u8,
    base: Style,
    style: Style,
    wrap: bool,
    width: u16,
    i: usize = 0,
    row: usize = 0,
    /// Saturates, so an endless clipped line cannot overflow it.
    col: u16 = 0,

    fn init(widget: AnsiText, width: u16) Iterator {
        return .{
            .content = widget.content,
            .base = widget.style,
            .style = widget.style,
            .wrap = widget.wrap,
            .width = width,
        };
    }

    fn next(self: *Iterator) ?Glyph {
        while (self.i < self.content.len) {
            switch (self.content[self.i]) {
                '\n' => {
                    self.i += 1;
                    self.row += 1;
                    self.col = 0;
                    continue;
                },
                // Progress bars redraw their line this way.
                '\r' => {
                    self.i += 1;
                    self.col = 0;
                    continue;
                },
                '\t' => {
                    self.i += 1;
                    self.col = (self.col / 8 +| 1) *| 8;
                    continue;
                },
                0x1b => {
                    self.escape();
                    continue;
                },
                else => {},
            }

            var it = text.codepoints(self.content[self.i..]);
            const c = it.next().?;
            self.i += c.bytes.len;
            const w = text.charWidth(c.cp);
            if (w == 0) continue;
            if (self.col +| w > self.width) {
                if (!self.wrap or w > self.width) continue;
                self.row += 1;
                self.col = 0;
            }
            defer self.col += w;
            // An invalid byte must not reach the terminal as it is.
            const bytes = if (c.cp == 0xfffd) "\u{fffd}" else c.bytes;
            return .{ .row = self.row, .col = self.col, .bytes = bytes, .style = self.style };
        }
        return null;
    }

    /// Consumes the sequence at `i`, applying it when it is SGR. One cut
    /// off by the end of the content is dropped.
    fn escape(self: *Iterator) void {
        const rest = self.content[self.i..];
        if (rest.len < 2) {
            self.i = self.content.len;
            return;
        }
        switch (rest[1]) {
            '[' => {
                for (rest[2..], 2..) |b, end| switch (b) {
                    0x40...0x7e => {
                        if (b == 'm') self.applySgr(rest[2..end]);
                        self.i += end + 1;
                        return;
                    },
                    0x20...0x3f => {},
                    // Malformed. Leave the byte, it may be a newline.
                    else => {
                        self.i += end;
                        return;
                    },
                };
                self.i = self.content.len;
            },
            // Strings, such as window titles and hyperlinks. They end in
            // BEL or ESC \.
            ']', 'P', '_', '^', 'X' => {
                for (rest[2..], 2..) |b, end| {
                    if (b == 0x07) {
                        self.i += end + 1;
                        return;
                    }
                    if (b == 0x1b) {
                        const terminated = end + 1 < rest.len and rest[end + 1] == '\\';
                        self.i += if (terminated) end + 2 else end;
                        return;
                    }
                    if (b == '\n') {
                        self.i += end;
                        return;
                    }
                }
                self.i = self.content.len;
            },
            // Two-byte sequences, and those with one intermediate byte.
            0x20...0x2f => self.i += @min(3, rest.len),
            0x30...0x4f, 0x51...0x57, 0x59...0x5a, 0x5c, 0x60...0x7e => self.i += 2,
            else => self.i += 1,
        }
    }

    fn applySgr(self: *Iterator, params: []const u8) void {
        var it = std.mem.splitScalar(u8, params, ';');
        while (it.next()) |param| {
            const n = if (param.len == 0) 0 else std.fmt.parseInt(u8, param, 10) catch continue;
            const st = &self.style;
            switch (n) {
                0 => st.* = self.base,
                1 => st.mods.bold = true,
                2 => st.mods.dim = true,
                3 => st.mods.italic = true,
                4 => st.mods.underline = true,
                5 => st.mods.blink = true,
                7 => st.mods.reverse = true,
                8 => st.mods.hidden = true,
                9 => st.mods.crossed_out = true,
                22 => {
                    st.mods.bold = false;
                    st.mods.dim = false;
                },
                23 => st.mods.italic = false,
                24 => st.mods.underline = false,
                25 => st.mods.blink = false,
                27 => st.mods.reverse = false,
                28 => st.mods.hidden = false,
                29 => st.mods.crossed_out = false,
                30...37 => st.fg = palette(n - 30),
                38 => st.fg = extended(&it) orelse return,
                39 => st.fg = self.base.fg,
                40...47 => st.bg = palette(n - 40),
                48 => st.bg = extended(&it) orelse return,
                49 => st.bg = self.base.bg,
                90...97 => st.fg = palette(n - 90 + 8),
                100...107 => st.bg = palette(n - 100 + 8),
                else => {},
            }
        }
    }

    fn palette(n: u8) Color {
        return switch (n) {
            0 => .black,
            1 => .red,
            2 => .green,
            3 => .yellow,
            4 => .blue,
            5 => .magenta,
            6 => .cyan,
            7 => .white,
            8 => .bright_black,
            9 => .bright_red,
            10 => .bright_green,
            11 => .bright_yellow,
            12 => .bright_blue,
            13 => .bright_magenta,
            14 => .bright_cyan,
            else => .bright_white,
        };
    }

    /// The color after a 38 or 48: `5;n` or `2;r;g;b`.
    fn extended(it: *std.mem.SplitIterator(u8, .scalar)) ?Color {
        return switch (number(it) orelse return null) {
            5 => .{ .indexed = number(it) orelse return null },
            2 => .rgbOf(
                number(it) orelse return null,
                number(it) orelse return null,
                number(it) orelse return null,
            ),
            else => null,
        };
    }

    fn number(it: *std.mem.SplitIterator(u8, .scalar)) ?u8 {
        return std.fmt.parseInt(u8, it.next() orelse return null, 10) catch null;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sequences color the text and never show" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 1));
    defer buf.deinit();
    (AnsiText{ .content = "\x1b[1;32mok\x1b[0m \x1b[38;5;214mwarn\x1b[39m \x1b[48;2;1;2;3mx" }).render(buf.area, &buf);

    try testing.expectEqualStrings("o", buf.getCell(0, 0).bytes());
    try testing.expectEqual(Color.green, buf.getCell(0, 0).style.fg);
    try testing.expect(buf.getCell(0, 0).style.mods.bold);
    try testing.expectEqual(Style.default, buf.getCell(2, 0).style);
    try testing.expectEqual(Color{ .indexed = 214 }, buf.getCell(3, 0).style.fg);
    try testing.expectEqual(Color.default, buf.getCell(7, 0).style.fg);
    try testing.expectEqual(Color.rgbOf(1, 2, 3), buf.getCell(8, 0).style.bg);
}

test "a reset returns to the widget's own style" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();
    const base = Style.default.withFg(.cyan);
    (AnsiText{ .content = "\x1b[31ma\x1b[mb", .style = base }).render(buf.area, &buf);
    try testing.expectEqual(Color.red, buf.getCell(0, 0).style.fg);
    try testing.expectEqual(base, buf.getCell(1, 0).style);
}

test "other control sequences are dropped" {
    try expectRender(testing.allocator, 12, 2, AnsiText{
        .content = "\x1b[2J\x1b]0;title\x07a\x1b]8;;http://x\x1b\\b\x1b(Bc\x1b[?25l\x07d\r\ne\x1b[3",
    }, "abcd\ne");
}

test "an unterminated string stops at the end of its line" {
    try expectRender(testing.allocator, 8, 2, AnsiText{ .content = "a\x1b]0;oops\nb" }, "a\nb");
}

test "long lines wrap at the column, or clip" {
    const wrapped: AnsiText = .{ .content = "abcdefg\nh" };
    try expectRender(testing.allocator, 3, 4, wrapped, "abc\ndef\ng\nh");
    try testing.expectEqual(@as(usize, 4), wrapped.lineCount(3));

    const clipped: AnsiText = .{ .content = "abcdefg\nh", .wrap = false };
    try expectRender(testing.allocator, 3, 4, clipped, "abc\nh");
    try testing.expectEqual(@as(usize, 2), clipped.lineCount(3));
}

test "scroll keeps the colors set above the first visible row" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();
    (AnsiText{ .content = "\x1b[31ma\nb", .scroll = 1 }).render(buf.area, &buf);
    try testing.expectEqualStrings("b", buf.getCell(0, 0).bytes());
    try testing.expectEqual(Color.red, buf.getCell(0, 0).style.fg);
}

test "tabs, carriage returns and wide characters" {
    try expectRender(testing.allocator, 12, 2, AnsiText{ .content = "a\tb\n10%\r20%" }, "a       b\n20%");
    // The second glyph has one column left, so it moves to the next row.
    try expectRender(testing.allocator, 3, 2, AnsiText{ .content = "世界" }, "世\n界");
}

test "invalid utf-8 becomes a replacement character" {
    try expectRender(testing.allocator, 4, 1, AnsiText{ .content = "a\xffb" }, "a\u{fffd}b");
}

test "line count ignores a final newline and survives odd sizes" {
    try testing.expectEqual(@as(usize, 1), (AnsiText{ .content = "a\n" }).lineCount(5));
    try testing.expectEqual(@as(usize, 0), (AnsiText{ .content = "" }).lineCount(5));
    try testing.expectEqual(@as(usize, 0), (AnsiText{ .content = "a" }).lineCount(0));
    // A wide character can never fit in one column.
    try testing.expectEqual(@as(usize, 1), (AnsiText{ .content = "世a" }).lineCount(1));
}
