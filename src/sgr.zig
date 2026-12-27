//! Colors and attributes as programs write them.

const std = @import("std");
const style_mod = @import("style.zig");

const Color = style_mod.Color;
const Style = style_mod.Style;

/// Applies the parameters of an `ESC [ ... m` sequence to a style. A reset
/// goes back to `base`.
pub fn apply(st: *Style, base: Style, params: []const u8) void {
    var it = std.mem.splitScalar(u8, params, ';');
    while (it.next()) |param| {
        const n = if (param.len == 0) 0 else std.fmt.parseInt(u8, param, 10) catch continue;
        switch (n) {
            0 => st.* = base,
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
            39 => st.fg = base.fg,
            40...47 => st.bg = palette(n - 40),
            48 => st.bg = extended(&it) orelse return,
            49 => st.bg = base.bg,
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
