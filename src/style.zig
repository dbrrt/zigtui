//! Colors, text modifiers and the `Style` type applied to buffer cells.

const std = @import("std");

/// A terminal color. Supports the 16 ANSI colors, the 256-color palette
/// and 24-bit RGB.
pub const Color = union(enum) {
    /// The terminal's default foreground/background color.
    default,
    black,
    red,
    green,
    yellow,
    blue,
    magenta,
    cyan,
    white,
    bright_black,
    bright_red,
    bright_green,
    bright_yellow,
    bright_blue,
    bright_magenta,
    bright_cyan,
    bright_white,
    /// An index into the terminal's 256-color palette.
    indexed: u8,
    /// A 24-bit true color.
    rgb: Rgb,

    pub const Rgb = struct { r: u8, g: u8, b: u8 };

    pub fn rgbOf(r: u8, g: u8, b: u8) Color {
        return .{ .rgb = .{ .r = r, .g = g, .b = b } };
    }

    pub fn eql(a: Color, b: Color) bool {
        return std.meta.eql(a, b);
    }

    /// Writes the ANSI SGR parameters selecting this color.
    /// `ground` selects between foreground and background codes.
    pub fn writeSgr(self: Color, writer: anytype, ground: enum { fg, bg }) !void {
        const base: u8 = switch (ground) {
            .fg => 30,
            .bg => 40,
        };
        switch (self) {
            .default => try writer.print("{d}", .{base + 9}),
            .black => try writer.print("{d}", .{base + 0}),
            .red => try writer.print("{d}", .{base + 1}),
            .green => try writer.print("{d}", .{base + 2}),
            .yellow => try writer.print("{d}", .{base + 3}),
            .blue => try writer.print("{d}", .{base + 4}),
            .magenta => try writer.print("{d}", .{base + 5}),
            .cyan => try writer.print("{d}", .{base + 6}),
            .white => try writer.print("{d}", .{base + 7}),
            .bright_black => try writer.print("{d}", .{base + 60}),
            .bright_red => try writer.print("{d}", .{base + 61}),
            .bright_green => try writer.print("{d}", .{base + 62}),
            .bright_yellow => try writer.print("{d}", .{base + 63}),
            .bright_blue => try writer.print("{d}", .{base + 64}),
            .bright_magenta => try writer.print("{d}", .{base + 65}),
            .bright_cyan => try writer.print("{d}", .{base + 66}),
            .bright_white => try writer.print("{d}", .{base + 67}),
            .indexed => |i| try writer.print("{d};5;{d}", .{ base + 8, i }),
            .rgb => |c| try writer.print("{d};2;{d};{d};{d}", .{ base + 8, c.r, c.g, c.b }),
        }
    }
};

/// Text attributes that can be combined.
pub const Modifier = packed struct(u8) {
    bold: bool = false,
    dim: bool = false,
    italic: bool = false,
    underline: bool = false,
    blink: bool = false,
    reverse: bool = false,
    hidden: bool = false,
    crossed_out: bool = false,

    pub const none: Modifier = .{};

    pub fn eql(a: Modifier, b: Modifier) bool {
        return @as(u8, @bitCast(a)) == @as(u8, @bitCast(b));
    }
};

/// The visual style of a cell: colors plus modifiers.
pub const Style = struct {
    fg: Color = .default,
    bg: Color = .default,
    mods: Modifier = .{},

    pub const default: Style = .{};

    pub fn eql(a: Style, b: Style) bool {
        return a.fg.eql(b.fg) and a.bg.eql(b.bg) and a.mods.eql(b.mods);
    }

    /// This style on top of `base`: colors left at the default come from
    /// `base`, and modifiers add up.
    pub fn over(self: Style, base: Style) Style {
        return .{
            .fg = if (self.fg == .default) base.fg else self.fg,
            .bg = if (self.bg == .default) base.bg else self.bg,
            .mods = @bitCast(@as(u8, @bitCast(self.mods)) | @as(u8, @bitCast(base.mods))),
        };
    }

    // Fluent builders, e.g. `Style.default.withFg(.red).withBold()`.

    pub fn withFg(self: Style, color: Color) Style {
        var s = self;
        s.fg = color;
        return s;
    }

    pub fn withBg(self: Style, color: Color) Style {
        var s = self;
        s.bg = color;
        return s;
    }

    pub fn withBold(self: Style) Style {
        var s = self;
        s.mods.bold = true;
        return s;
    }

    pub fn withDim(self: Style) Style {
        var s = self;
        s.mods.dim = true;
        return s;
    }

    pub fn withItalic(self: Style) Style {
        var s = self;
        s.mods.italic = true;
        return s;
    }

    pub fn withUnderline(self: Style) Style {
        var s = self;
        s.mods.underline = true;
        return s;
    }

    pub fn withReverse(self: Style) Style {
        var s = self;
        s.mods.reverse = true;
        return s;
    }

    /// Writes the full SGR escape sequence that switches the terminal
    /// to this style (resetting anything set before).
    pub fn writeSgr(self: Style, writer: anytype) !void {
        try writer.writeAll("\x1b[0");
        if (self.mods.bold) try writer.writeAll(";1");
        if (self.mods.dim) try writer.writeAll(";2");
        if (self.mods.italic) try writer.writeAll(";3");
        if (self.mods.underline) try writer.writeAll(";4");
        if (self.mods.blink) try writer.writeAll(";5");
        if (self.mods.reverse) try writer.writeAll(";7");
        if (self.mods.hidden) try writer.writeAll(";8");
        if (self.mods.crossed_out) try writer.writeAll(";9");
        if (!self.fg.eql(.default)) {
            try writer.writeAll(";");
            try self.fg.writeSgr(writer, .fg);
        }
        if (!self.bg.eql(.default)) {
            try writer.writeAll(";");
            try self.bg.writeSgr(writer, .bg);
        }
        try writer.writeAll("m");
    }
};

test "style equality" {
    const a = Style.default.withFg(.red).withBold();
    const b = Style.default.withFg(.red).withBold();
    try std.testing.expect(a.eql(b));
    try std.testing.expect(!a.eql(Style.default));
}

test "color sgr rendering" {
    var buf: [64]u8 = undefined;
    var w = std.Io.Writer.fixed(&buf);
    try Style.default.withFg(Color.rgbOf(1, 2, 3)).writeSgr(&w);
    try std.testing.expectEqualStrings("\x1b[0;38;2;1;2;3m", w.buffered());
}
