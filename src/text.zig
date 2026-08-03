//! Character width and line wrapping.
//!
//! Terminals render some codepoints in two columns (CJK, most emoji) and
//! some in zero (combining marks). Every widget that positions text must
//! agree on those widths or columns drift, so the arithmetic lives here.

const std = @import("std");

/// Number of terminal columns a single codepoint occupies: 0, 1 or 2.
///
/// This covers the East Asian Wide and Fullwidth ranges plus the common
/// emoji blocks — not the full Unicode width tables, but enough that
/// ordinary text, box drawing and emoji line up.
pub fn charWidth(cp: u21) u2 {
    // C0/C1 controls occupy no columns.
    if (cp < 0x20 or (cp >= 0x7f and cp < 0xa0)) return 0;

    // Combining marks attach to the previous character.
    if (inAny(cp, &.{
        .{ 0x0300, 0x036f }, // combining diacriticals
        .{ 0x0483, 0x0489 },
        .{ 0x0591, 0x05bd },
        .{ 0x0610, 0x061a },
        .{ 0x064b, 0x065f },
        .{ 0x0670, 0x0670 },
        .{ 0x06d6, 0x06dc },
        .{ 0x0e31, 0x0e31 },
        .{ 0x0e34, 0x0e3a },
        .{ 0x1ab0, 0x1aff },
        .{ 0x1dc0, 0x1dff },
        .{ 0x200b, 0x200f }, // zero-width space/joiners/marks
        .{ 0x20d0, 0x20f0 },
        .{ 0xfe00, 0xfe0f }, // variation selectors
        .{ 0xfe20, 0xfe2f },
        .{ 0xfeff, 0xfeff }, // BOM
    })) return 0;

    // Double-width ranges.
    if (inAny(cp, &.{
        .{ 0x1100, 0x115f }, // Hangul Jamo
        .{ 0x2e80, 0x303e }, // CJK radicals, Kangxi, CJK symbols
        .{ 0x3041, 0x33ff }, // Hiragana through CJK compatibility
        .{ 0x3400, 0x4dbf }, // CJK ext A
        .{ 0x4e00, 0x9fff }, // CJK unified
        .{ 0xa000, 0xa4cf }, // Yi
        .{ 0xac00, 0xd7a3 }, // Hangul syllables
        .{ 0xf900, 0xfaff }, // CJK compatibility ideographs
        .{ 0xfe30, 0xfe6f }, // CJK compatibility forms
        .{ 0xff00, 0xff60 }, // fullwidth forms
        .{ 0xffe0, 0xffe6 },
        .{ 0x1f300, 0x1f64f }, // emoji: symbols & pictographs, emoticons
        .{ 0x1f680, 0x1f6ff }, // transport & map
        .{ 0x1f900, 0x1f9ff }, // supplemental symbols
        .{ 0x20000, 0x3fffd }, // CJK ext B+
    })) return 2;

    return 1;
}

fn inAny(cp: u21, ranges: []const [2]u21) bool {
    for (ranges) |r| {
        if (cp >= r[0] and cp <= r[1]) return true;
    }
    return false;
}

/// Total display width of a UTF-8 string, in terminal columns.
/// Invalid UTF-8 is counted as one column per byte.
pub fn width(text: []const u8) u16 {
    var total: u32 = 0;
    var it = codepoints(text);
    while (it.next()) |c| total += charWidth(c.cp);
    return std.math.lossyCast(u16, total);
}

pub const Codepoint = struct {
    cp: u21,
    /// The UTF-8 bytes of this codepoint, as a slice of the input.
    bytes: []const u8,
    /// Byte offset of `bytes` within the input.
    offset: usize,
};

/// Iterates codepoints, tolerating invalid UTF-8 by yielding the
/// replacement character for each bad byte rather than failing.
pub fn codepoints(text: []const u8) CodepointIterator {
    return .{ .text = text };
}

pub const CodepointIterator = struct {
    text: []const u8,
    i: usize = 0,

    pub fn next(self: *CodepointIterator) ?Codepoint {
        if (self.i >= self.text.len) return null;
        const start = self.i;
        const len = std.unicode.utf8ByteSequenceLength(self.text[start]) catch {
            self.i += 1;
            return .{ .cp = 0xfffd, .bytes = self.text[start..self.i], .offset = start };
        };
        if (start + len > self.text.len) {
            self.i = self.text.len;
            return .{ .cp = 0xfffd, .bytes = self.text[start..self.i], .offset = start };
        }
        self.i += len;
        const cp = std.unicode.utf8Decode(self.text[start..self.i]) catch 0xfffd;
        return .{ .cp = cp, .bytes = self.text[start..self.i], .offset = start };
    }
};

/// Byte index of the codepoint boundary `n` codepoints before `index`.
pub fn prevBoundary(text: []const u8, index: usize) usize {
    if (index == 0) return 0;
    var i = index - 1;
    while (i > 0 and isContinuation(text[i])) i -= 1;
    return i;
}

/// Byte index of the next codepoint boundary after `index`.
pub fn nextBoundary(text: []const u8, index: usize) usize {
    if (index >= text.len) return text.len;
    const len = std.unicode.utf8ByteSequenceLength(text[index]) catch 1;
    return @min(index + len, text.len);
}

fn isContinuation(byte: u8) bool {
    return byte & 0xc0 == 0x80;
}

/// The longest prefix of `text` that fits within `max_width` columns.
pub fn truncate(text: []const u8, max_width: u16) []const u8 {
    var used: u32 = 0;
    var it = codepoints(text);
    while (it.next()) |c| {
        const w = charWidth(c.cp);
        if (used + w > max_width) return text[0..c.offset];
        used += w;
    }
    return text;
}

/// Wraps `text` into lines of at most `max_width` columns, breaking at
/// spaces where possible and mid-word only when a single word is too
/// long to fit. Existing newlines are preserved as hard breaks.
pub fn wrap(text: []const u8, max_width: u16) WrapIterator {
    return .{ .rest = text, .max_width = @max(max_width, 1) };
}

pub const WrapIterator = struct {
    rest: []const u8,
    max_width: u16,
    done: bool = false,

    pub fn next(self: *WrapIterator) ?[]const u8 {
        if (self.done) return null;
        const rest = self.rest;
        if (rest.len == 0) {
            self.done = true;
            return null;
        }

        // Scan until the line is full, a newline forces a break, or the
        // remainder fits entirely.
        var used: u32 = 0;
        var last_space: ?usize = null;
        var overflow_at: ?usize = null;
        var newline_at: ?usize = null;
        var it = codepoints(rest);
        while (it.next()) |c| {
            if (c.cp == '\n') {
                newline_at = c.offset;
                break;
            }
            const w = charWidth(c.cp);
            if (used + w > self.max_width) {
                overflow_at = c.offset;
                break;
            }
            if (c.cp == ' ') last_space = c.offset;
            used += w;
        }

        if (newline_at) |nl| {
            self.rest = rest[nl + 1 ..];
            return rest[0..nl];
        }
        if (overflow_at) |cut| {
            // When the overflowing character is itself a space, the text
            // before it filled the line exactly — break there rather
            // than backtracking to an earlier space.
            if (rest[cut] == ' ') {
                self.rest = std.mem.trimStart(u8, rest[cut + 1 ..], " ");
                return rest[0..cut];
            }
            // Otherwise prefer the last space; hard-cut a long word.
            if (last_space) |sp| {
                self.rest = std.mem.trimStart(u8, rest[sp + 1 ..], " ");
                return rest[0..sp];
            }
            self.rest = rest[cut..];
            return rest[0..cut];
        }
        // The whole remainder fits on this line.
        self.rest = "";
        self.done = true;
        return rest;
    }
};

test "ascii width" {
    try std.testing.expectEqual(@as(u16, 5), width("hello"));
    try std.testing.expectEqual(@as(u16, 0), width(""));
}

test "wide and zero width characters" {
    try std.testing.expectEqual(@as(u2, 2), charWidth('世'));
    try std.testing.expectEqual(@as(u2, 1), charWidth('a'));
    try std.testing.expectEqual(@as(u2, 0), charWidth(0x0301)); // combining acute
    try std.testing.expectEqual(@as(u16, 4), width("世界"));
    try std.testing.expectEqual(@as(u16, 6), width("ab世界"));
}

test "truncate respects wide characters" {
    // "世" is two columns, so a 3-column budget fits one plus one 'a'.
    try std.testing.expectEqualStrings("世a", truncate("世ab", 3));
    // A budget of 1 cannot fit a two-column character at all.
    try std.testing.expectEqualStrings("", truncate("世", 1));
}

test "codepoint boundaries" {
    const s = "aé世";
    try std.testing.expectEqual(@as(usize, 1), nextBoundary(s, 0));
    try std.testing.expectEqual(@as(usize, 3), nextBoundary(s, 1));
    try std.testing.expectEqual(@as(usize, 1), prevBoundary(s, 3));
}

test "wrap breaks at spaces" {
    var it = wrap("the quick brown fox", 10);
    try std.testing.expectEqualStrings("the quick", it.next().?);
    try std.testing.expectEqualStrings("brown fox", it.next().?);
    try std.testing.expect(it.next() == null);
}

test "wrap hard-breaks a word longer than the width" {
    var it = wrap("supercalifragilistic", 8);
    try std.testing.expectEqualStrings("supercal", it.next().?);
    try std.testing.expectEqualStrings("ifragili", it.next().?);
    try std.testing.expectEqualStrings("stic", it.next().?);
    try std.testing.expect(it.next() == null);
}

test "wrap uses the full width when a line ends exactly at the limit" {
    // "this message" is exactly 12 columns; the following space is the
    // break, so the line must not backtrack to the earlier space.
    var it = wrap("this message is here", 12);
    try std.testing.expectEqualStrings("this message", it.next().?);
    try std.testing.expectEqualStrings("is here", it.next().?);
    try std.testing.expect(it.next() == null);
}

test "wrap preserves explicit newlines" {
    var it = wrap("a\nb", 10);
    try std.testing.expectEqualStrings("a", it.next().?);
    try std.testing.expectEqualStrings("b", it.next().?);
    try std.testing.expect(it.next() == null);
}
