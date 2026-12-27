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

    /// The nearest color a terminal of this level can show.
    pub fn reduce(self: Color, level: ColorLevel) Color {
        return switch (level) {
            .truecolor => self,
            .none => .default,
            .ansi256 => switch (self) {
                .rgb => |c| .{ .indexed = nearestIndexed(c) },
                else => self,
            },
            .ansi16 => switch (self) {
                .rgb => |c| nearestNamed(c),
                .indexed => |i| if (i < 16) named[i] else nearestNamed(indexedRgb(i)),
                else => self,
            },
        };
    }

    const named = [16]Color{
        .black,        .red,            .green,        .yellow,
        .blue,         .magenta,        .cyan,         .white,
        .bright_black, .bright_red,     .bright_green, .bright_yellow,
        .bright_blue,  .bright_magenta, .bright_cyan,  .bright_white,
    };
    /// What xterm shows for them. Terminals differ, but not by much.
    const named_rgb = [16][3]u8{
        .{ 0, 0, 0 },       .{ 205, 0, 0 },   .{ 0, 205, 0 },   .{ 205, 205, 0 },
        .{ 0, 0, 238 },     .{ 205, 0, 205 }, .{ 0, 205, 205 }, .{ 229, 229, 229 },
        .{ 127, 127, 127 }, .{ 255, 0, 0 },   .{ 0, 255, 0 },   .{ 255, 255, 0 },
        .{ 92, 92, 255 },   .{ 255, 0, 255 }, .{ 0, 255, 255 }, .{ 255, 255, 255 },
    };
    /// What it looks like in most terminals, or null for the default color.
    pub fn toRgb(self: Color) ?Rgb {
        return switch (self) {
            .default => null,
            .rgb => |c| c,
            .indexed => |i| indexedRgb(i),
            else => for (named, 0..) |color, i| {
                if (self.eql(color)) break indexedRgb(@intCast(i));
            } else null,
        };
    }

    /// The contrast of two colors as WCAG defines it, from 1 to 21. Text
    /// needs 4.5, or 7 to be easy to read.
    pub fn contrast(a: Rgb, b: Rgb) f64 {
        const light = [2]f64{ luminance(a), luminance(b) };
        return (@max(light[0], light[1]) + 0.05) / (@min(light[0], light[1]) + 0.05);
    }

    fn luminance(c: Rgb) f64 {
        var sum: f64 = 0;
        inline for (.{ c.r, c.g, c.b }, .{ 0.2126, 0.7152, 0.0722 }) |channel, weight| {
            const v = @as(f64, @floatFromInt(channel)) / 255;
            sum += @as(f64, weight) * if (v <= 0.04045) v / 12.92 else std.math.pow(f64, (v + 0.055) / 1.055, 2.4);
        }
        return sum;
    }

    const cube = [6]u8{ 0, 95, 135, 175, 215, 255 };

    fn indexedRgb(i: u8) Rgb {
        if (i < 16) return .{ .r = named_rgb[i][0], .g = named_rgb[i][1], .b = named_rgb[i][2] };
        if (i >= 232) {
            const gray = 8 + (i - 232) * 10;
            return .{ .r = gray, .g = gray, .b = gray };
        }
        const n = i - 16;
        return .{ .r = cube[n / 36], .g = cube[n / 6 % 6], .b = cube[n % 6] };
    }

    fn distance(a: Rgb, b: Rgb) u32 {
        var sum: u32 = 0;
        inline for (.{ "r", "g", "b" }) |c| {
            const d = @as(i32, @field(a, c)) - @field(b, c);
            sum += @intCast(d * d);
        }
        return sum;
    }

    fn nearestNamed(c: Rgb) Color {
        var best: usize = 0;
        for (0..16) |i| {
            if (distance(c, indexedRgb(@intCast(i))) < distance(c, indexedRgb(@intCast(best)))) best = i;
        }
        return named[best];
    }

    fn nearestIndexed(c: Rgb) u8 {
        // The first 16 are left out: users change those.
        var best: u8 = 16;
        for (16..256) |i| {
            if (distance(c, indexedRgb(@intCast(i))) < distance(c, indexedRgb(best))) best = @intCast(i);
        }
        return best;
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

/// How many colors a terminal shows.
pub const ColorLevel = enum {
    none,
    ansi16,
    ansi256,
    truecolor,

    /// Works it out from the environment: `NO_COLOR`, `COLORTERM`, `TERM`.
    pub fn detect(environ: *const std.process.Environ.Map) ColorLevel {
        return fromVariables(.{
            .no_color = environ.get("NO_COLOR") orelse "",
            .colorterm = environ.get("COLORTERM") orelse "",
            .term = environ.get("TERM") orelse "",
        });
    }

    const Variables = struct { no_color: []const u8 = "", colorterm: []const u8 = "", term: []const u8 = "" };

    fn fromVariables(v: Variables) ColorLevel {
        if (v.no_color.len > 0 or std.mem.eql(u8, v.term, "dumb")) return .none;
        for ([_][]const u8{ "truecolor", "24bit" }) |name|
            if (std.mem.eql(u8, v.colorterm, name)) return .truecolor;
        for ([_][]const u8{ "direct", "kitty", "ghostty", "alacritty" }) |name|
            if (std.mem.indexOf(u8, v.term, name) != null) return .truecolor;
        if (std.mem.indexOf(u8, v.term, "256color") != null) return .ansi256;
        // The Windows console sets none of these and shows every color.
        return if (v.term.len == 0) .truecolor else .ansi16;
    }
};

test "color level from the environment" {
    const from = ColorLevel.fromVariables;
    try std.testing.expectEqual(.none, from(.{ .no_color = "1", .colorterm = "truecolor" }));
    try std.testing.expectEqual(.truecolor, from(.{ .colorterm = "truecolor", .term = "xterm-256color" }));
    try std.testing.expectEqual(.ansi256, from(.{ .term = "screen-256color" }));
    try std.testing.expectEqual(.ansi16, from(.{ .term = "linux" }));
    try std.testing.expectEqual(.truecolor, from(.{}));
}

test "colors reduce to the nearest one" {
    const orange = Color.rgbOf(255, 135, 0);
    try std.testing.expectEqual(Color{ .indexed = 208 }, orange.reduce(.ansi256));
    try std.testing.expectEqual(Color.bright_red, Color.rgbOf(250, 10, 10).reduce(.ansi16));
    try std.testing.expectEqual(Color{ .indexed = 244 }, Color.rgbOf(128, 128, 128).reduce(.ansi256));
    try std.testing.expectEqual(Color.red, (Color{ .indexed = 1 }).reduce(.ansi16));
    try std.testing.expectEqual(Color.default, orange.reduce(.none));
    try std.testing.expectEqual(orange, orange.reduce(.truecolor));
}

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

    pub fn reduce(self: Style, level: ColorLevel) Style {
        return .{ .fg = self.fg.reduce(level), .bg = self.bg.reduce(level), .mods = self.mods };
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
