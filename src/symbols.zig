//! `Symbols`: whether to draw with box lines, blocks and dots, or with plain
//! ASCII for terminals and fonts that lack them.

const std = @import("std");

pub const Symbols = enum {
    unicode,
    /// Lines, blocks, arrows and signs become ASCII on the way out. Letters
    /// of other scripts and emoji stay as they are.
    ascii,

    /// ASCII when the locale in the environment is not UTF-8.
    pub fn detect(environ: *const std.process.Environ.Map) Symbols {
        return fromLocale(.{ environ.get("LC_ALL"), environ.get("LC_CTYPE"), environ.get("LANG") });
    }

    fn fromLocale(names: [3]?[]const u8) Symbols {
        // The first one that is set decides.
        for (names) |entry| {
            const name = entry orelse continue;
            if (name.len == 0) continue;
            for ([_][]const u8{ "utf-8", "utf8" }) |utf8| {
                if (std.ascii.indexOfIgnoreCase(name, utf8) != null) return .unicode;
            }
            return .ascii;
        }
        // Windows sets none of them, and many containers do not either.
        return .unicode;
    }
};

/// What to draw in place of a symbol of one column, or null to keep it.
pub fn toAscii(symbol: []const u8) ?u8 {
    if (symbol.len < 2) return null;
    const n = std.unicode.utf8ByteSequenceLength(symbol[0]) catch return null;
    if (n != symbol.len) return null;
    const c = std.unicode.utf8Decode(symbol) catch return null;
    return switch (c) {
        // Punctuation.
        0xa0 => ' ',
        0xb7, '•', '∙', '⋅' => '*',
        '×' => 'x',
        '‐', '‑', '‒', '–', '—', '―' => '-',
        '‘', '’' => '\'',
        '“', '”' => '"',
        '‹', '«' => '<',
        '›', '»', '❯' => '>',
        '…', '⋯' => '.',
        // Arrows and triangles.
        '←', '⇐', '◀', '◂' => '<',
        '→', '⇒', '▶', '▸', '►' => '>',
        '↑', '⇑', '▲', '▴' => '^',
        '↓', '⇓', '▼', '▾' => 'v',
        '⏎', '↵' => '<',
        // Box drawing.
        '─', '━', '┄', '┅', '┈', '┉', '═', '╌', '╍', '╴', '╶', '╸', '╺', '╼', '╾' => '-',
        '│', '┃', '┆', '┇', '┊', '┋', '║', '╎', '╏', '╵', '╷', '╹', '╻', '╽', '╿' => '|',
        '╱' => '/',
        '╲' => '\\',
        '╳' => 'x',
        0x250c...0x254b, 0x2552...0x2570 => '+',
        // Blocks, by how much of the cell they fill.
        '▀', '▔' => '"',
        '▁' => '_',
        '▂' => '.',
        '▃' => '-',
        '▄' => '=',
        '▅' => '+',
        '▆' => '*',
        '▇' => '%',
        '█' => '#',
        '▉', '▊', '▋' => '#',
        '▌', '▍', '▎', '▏', '▐', '▕' => '|',
        '░' => '.',
        '▒' => ':',
        '▓' => '%',
        '▖', '▗', '▘', '▝' => '.',
        '▚', '▞' => ':',
        '▙', '▛', '▜', '▟' => '*',
        0x1fb00...0x1fb3b => blk: {
            const off = c - 0x1fb00;
            const mask: u6 = @intCast(off + 1 + off / 20);
            break :blk " .:+*#"[@popCount(mask)];
        },
        // Signs.
        '■', '▪', '◼' => '#',
        '□', '▫', '◻', '☐' => '-',
        '●', '◉', '◆', '★', '◐', '◑', '◒', '◓' => '*',
        '○', '◌', '◇', '☆', '◯' => 'o',
        '◜', '◝', '◞', '◟', '◠', '◡' => 'o',
        '✓', '✔', '☑' => 'v',
        '✗', '✘', '✕', '✖', '☒' => 'x',
        '∅' => '0',
        '⊘' => '-',
        '∞' => '-',
        // Braille, by the number of dots.
        0x2800...0x28ff => " ..::**##"[@popCount(c - 0x2800)],
        else => null,
    };
}

const testing = std.testing;

test "the locale decides" {
    try testing.expectEqual(.unicode, Symbols.fromLocale(.{ null, null, "en_US.UTF-8" }));
    try testing.expectEqual(.ascii, Symbols.fromLocale(.{ "C", null, "en_US.UTF-8" }));
    try testing.expectEqual(.unicode, Symbols.fromLocale(.{ "", "de_CH.utf8", "C" }));
    try testing.expectEqual(.ascii, Symbols.fromLocale(.{ null, null, "POSIX" }));
    try testing.expectEqual(.unicode, Symbols.fromLocale(.{ null, null, null }));
}

test "symbols become ASCII and letters stay" {
    for ([_][]const u8{ "╭", "━", "┃", "█", "▙", "🬀", "🬻", "⣿", "✓", "▸" }, "+-|#*.##v>") |symbol, expected| try testing.expectEqual(expected, toAscii(symbol).?);
    for ([_][]const u8{ "a", "é", "世", "👍", "" }) |symbol| try testing.expectEqual(null, toAscii(symbol));
}
