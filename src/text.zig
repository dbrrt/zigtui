//! Character width and line wrapping.
//!
//! Terminals render some characters in two columns (CJK, most emoji), and
//! one character may be several codepoints. Every widget that positions text must
//! agree on those widths or columns drift, so the arithmetic lives here.

const std = @import("std");
const unicode = @import("unicode.zig");

/// Number of terminal columns a single codepoint occupies: 0, 1 or 2.
///
/// Text is made of grapheme clusters, whose width is not always the sum of
/// their codepoints. Use `width` or `graphemes` unless you know better.
pub fn charWidth(cp: u21) u2 {
    if (cp >= 0x20 and cp < 0x7f) return 1;
    return lookup(&unicode.widths, cp) orelse 1;
}

fn classOf(cp: u21) unicode.Class {
    if (cp >= 0x20 and cp < 0x7f) return .other;
    return lookup(&unicode.classes, cp) orelse .other;
}

pub fn lookup(ranges: anytype, cp: u21) ?@TypeOf(ranges[0].value) {
    var low: usize = 0;
    var high: usize = ranges.len;
    while (low < high) {
        const mid = low + (high - low) / 2;
        const range = ranges[mid];
        if (cp < range.first) {
            high = mid;
        } else if (cp > range.last) {
            low = mid + 1;
        } else return range.value;
    }
    return null;
}

/// What a reader sees as one character. It may be several codepoints: a
/// letter with its accents, or a joined emoji.
pub const Grapheme = struct {
    /// The first codepoint.
    cp: u21,
    /// The UTF-8 bytes, as a slice of the input.
    bytes: []const u8,
    /// Byte offset of `bytes` within the input.
    offset: usize,
    /// Terminal columns: 0, 1 or 2.
    width: u2,

    /// A line end, `\n` or `\r\n`.
    pub fn isNewline(self: Grapheme) bool {
        return self.bytes[self.bytes.len - 1] == '\n';
    }
};

/// Iterates grapheme clusters by the rules of Unicode annex 29. Invalid
/// UTF-8 yields one cluster per bad byte.
pub fn graphemes(text: []const u8) GraphemeIterator {
    return .{ .text = text };
}

pub const GraphemeIterator = struct {
    text: []const u8,
    i: usize = 0,

    pub fn next(self: *GraphemeIterator) ?Grapheme {
        const start = self.i;
        if (start >= self.text.len) return null;
        // Printable ASCII followed by ASCII never joins.
        const b = self.text[start];
        if (b >= 0x20 and b < 0x7f and (start + 1 == self.text.len or self.text[start + 1] < 0x80)) {
            self.i += 1;
            return .{ .cp = b, .bytes = self.text[start..self.i], .offset = start, .width = 1 };
        }

        var it: CodepointIterator = .{ .text = self.text, .i = start };
        const first = it.next().?;
        var state: ClusterState = .init(classOf(first.cp));
        var columns: u8 = charWidth(first.cp);
        var end = it.i;
        while (it.next()) |c| {
            if (state.breaksBefore(classOf(c.cp))) break;
            end = it.i;
            // The selector that asks for the emoji form of a character.
            if (c.cp == 0xfe0f and columns == 1 and lookup(&unicode.narrow_emoji, first.cp) != null)
                columns = 2;
            columns = @min(2, columns + charWidth(c.cp));
        }
        self.i = end;
        return .{
            .cp = first.cp,
            .bytes = self.text[start..end],
            .offset = start,
            .width = @intCast(columns),
        };
    }
};

/// What came before in the current cluster, as far as the rules look back.
const ClusterState = struct {
    prev: unicode.Class,
    /// An odd number of regional indicators so far: half a flag.
    half_flag: bool,
    /// A pictograph, then only extenders.
    pictograph: bool,
    /// A consonant, then only extenders and linkers.
    conjunct: enum { none, consonant, linked },

    fn init(first: unicode.Class) ClusterState {
        return .{
            .prev = first,
            .half_flag = first == .regional_indicator,
            .pictograph = first == .pictographic,
            .conjunct = if (first == .consonant) .consonant else .none,
        };
    }

    /// Whether a new cluster starts at `next`. If not, takes it in.
    fn breaksBefore(self: *ClusterState, next: unicode.Class) bool {
        if (self.isBreak(next)) return true;
        self.half_flag = next == .regional_indicator and !self.half_flag;
        const extends = next == .extend or next == .extend_only or next == .linker;
        self.pictograph = next == .pictographic or
            (self.pictograph and (extends or (next == .zwj and self.prev != .zwj)));
        self.conjunct = switch (next) {
            .consonant => .consonant,
            .linker => if (self.conjunct == .none) .none else .linked,
            .extend, .zwj => self.conjunct,
            else => .none,
        };
        self.prev = next;
        return false;
    }

    fn isBreak(self: ClusterState, next: unicode.Class) bool {
        const prev = self.prev;
        if (prev == .cr) return next != .lf;
        if (prev == .control or prev == .lf) return true;
        return switch (next) {
            .control, .cr, .lf => true,
            .extend, .extend_only, .linker, .zwj, .spacing_mark => false,
            else => if (prev == .prepend) false else switch (next) {
                .l, .lv, .lvt => prev != .l,
                .v => !(prev == .l or prev == .lv or prev == .v),
                .t => !(prev == .lv or prev == .v or prev == .lvt or prev == .t),
                .pictographic => !(prev == .zwj and self.pictograph),
                .regional_indicator => !(prev == .regional_indicator and self.half_flag),
                .consonant => self.conjunct != .linked,
                else => true,
            },
        };
    }
};

/// Total display width of a UTF-8 string, in terminal columns.
/// Invalid UTF-8 is counted as one column per byte.
pub fn width(text: []const u8) u16 {
    var total: u32 = 0;
    var it = graphemes(text);
    while (it.next()) |g| total += g.width;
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

/// Byte index of the codepoint before `index`, which is above 0.
pub fn prevCodepoint(text: []const u8, index: usize) usize {
    var i = index - 1;
    while (i > 0 and text[i] & 0xc0 == 0x80) i -= 1;
    return i;
}

/// Byte index where the grapheme cluster before `index` starts.
pub fn prevBoundary(text: []const u8, index: usize) usize {
    // Clusters are found forwards, so start from the last place that is
    // certain to be a boundary: after a line break, or between ASCII.
    var from = @min(index, text.len) -| 1;
    while (from > 0) : (from -= 1) {
        if (text[from] < 0x80 and text[from - 1] < 0x80 and text[from] != '\n') break;
    }
    var it: GraphemeIterator = .{ .text = text[0..@min(index, text.len)], .i = from };
    var last = from;
    while (it.next()) |g| last = g.offset;
    return last;
}

/// Byte index of the next grapheme cluster boundary after `index`.
pub fn nextBoundary(text: []const u8, index: usize) usize {
    var it: GraphemeIterator = .{ .text = text, .i = @min(index, text.len) };
    _ = it.next();
    return it.i;
}

/// The longest prefix of `text` that fits within `max_width` columns.
pub fn truncate(text: []const u8, max_width: u16) []const u8 {
    var used: u32 = 0;
    var it = graphemes(text);
    while (it.next()) |g| {
        if (used + g.width > max_width) return text[0..g.offset];
        used += g.width;
    }
    return text;
}

/// Wraps `text` into lines of at most `max_width` columns, breaking at
/// spaces, after hyphens and between CJK characters where possible, and
/// mid-word only when a single word is too long to fit. Existing newlines
/// are preserved as hard breaks.
///
/// A character wider than `max_width` gets a line of its own.
pub fn wrap(text: []const u8, max_width: u16) WrapIterator {
    return wrapWith(text, max_width, .{});
}

pub fn wrapWith(text: []const u8, max_width: u16, options: WrapOptions) WrapIterator {
    return .{ .text = text, .max_width = @max(max_width, 1), .options = options };
}

pub const WrapOptions = struct {
    /// Keep a column free for a hyphen when a long word is cut.
    hyphenate: bool = false,
};

pub const WrapIterator = struct {
    text: []const u8,
    max_width: u16,
    options: WrapOptions = .{},
    i: usize = 0,
    /// Whether to draw a hyphen after the line `next` just returned. It
    /// was cut at a soft hyphen, or mid-word with `hyphenate`.
    hyphen: bool = false,

    pub fn next(self: *WrapIterator) ?[]const u8 {
        self.hyphen = false;
        if (self.i >= self.text.len) return null;
        const start = self.i;
        const found = findBreak(PlainSource{ .text = self.text, .i = start }, self.max_width, self.options);
        self.i = found.next;
        self.hyphen = found.hyphen;
        return self.text[start..found.end];
    }
};

const PlainSource = struct {
    text: []const u8,
    i: usize,

    pub const Pos = usize;

    pub fn next(self: *PlainSource) ?Token(usize) {
        var it: GraphemeIterator = .{ .text = self.text, .i = self.i };
        const g = it.next() orelse return null;
        self.i = it.i;
        return .{ .cp = g.cp, .width = g.width, .newline = g.isNewline(), .at = g.offset, .after = it.i };
    }
};

/// One cluster as the line breaker sees it, with the positions around it.
pub fn Token(comptime Pos: type) type {
    return struct { cp: u21, width: u2, newline: bool, at: Pos, after: Pos };
}

pub fn Break(comptime Pos: type) type {
    return struct {
        /// Where the line's text ends.
        end: Pos,
        /// Where the next line starts.
        next: Pos,
        hyphen: bool = false,
    };
}

/// Finds the end of one line. `source` is a copyable iterator of `Token`s
/// with at least one left.
pub fn findBreak(source: anytype, max_width: u16, options: WrapOptions) Break(@TypeOf(source).Pos) {
    const Pos = @TypeOf(source).Pos;
    var it = source;
    var used: u32 = 0;
    var prev: ?u21 = null;
    var prev2: ?u21 = null;
    // The last place the line may end.
    var best: ?Break(Pos) = null;
    // The last place a cut word leaves room for a hyphen.
    var cut: ?Break(Pos) = null;
    var last: Pos = undefined;

    while (it.next()) |tok| {
        if (tok.newline) return .{ .end = tok.at, .next = tok.after };
        if (prev) |p| {
            const after_hyphen = p == '-' and isWord(tok.cp) and prev2 != null and isWord(prev2.?);
            if (after_hyphen or breaksBetween(p, tok.cp)) best = .{ .end = tok.at, .next = tok.at };
        }
        if (used + tok.width > max_width) {
            // A space that overflows means the text before it filled the
            // line exactly.
            if (tok.cp == ' ') return .{ .end = tok.at, .next = skipSpaces(it, tok.after) };
            if (best) |b| return b;
            if (options.hyphenate and prev != null and isWord(prev.?) and isWord(tok.cp)) {
                if (cut) |c| return c;
            }
            // Take at least one character, or this would never advance.
            if (prev == null) return .{ .end = tok.after, .next = tok.after };
            return .{ .end = tok.at, .next = tok.at };
        }
        if (tok.cp == ' ') {
            best = .{ .end = tok.at, .next = skipSpaces(it, tok.after) };
        } else if (tok.cp == 0xad and used < max_width) {
            best = .{ .end = tok.at, .next = tok.after, .hyphen = true };
        } else if (used > 0 and used < max_width and prev != null and isWord(prev.?) and isWord(tok.cp)) {
            cut = .{ .end = tok.at, .next = tok.at, .hyphen = true };
        }
        used += tok.width;
        if (tok.width > 0) {
            prev2 = prev;
            prev = tok.cp;
        }
        last = tok.after;
    }
    return .{ .end = last, .next = last };
}

fn skipSpaces(source: anytype, from: @TypeOf(source).Pos) @TypeOf(source).Pos {
    var it = source;
    var pos = from;
    while (it.next()) |tok| {
        if (tok.cp != ' ') break;
        pos = tok.after;
    }
    return pos;
}

fn isWord(cp: u21) bool {
    return switch (cp) {
        '0'...'9', 'A'...'Z', 'a'...'z' => true,
        else => cp >= 0xc0 and !isCjk(cp) and charWidth(cp) == 1,
    };
}

/// Scripts written without spaces, where a line may end almost anywhere.
fn isCjk(cp: u21) bool {
    return switch (cp) {
        0x2e80...0x30ff, 0x31f0...0x31ff, 0x3400...0x4dbf, 0x4e00...0x9fff => true,
        0xf900...0xfaff, 0xff01...0xff60, 0x20000...0x3fffd => true,
        else => false,
    };
}

fn breaksBetween(before: u21, after: u21) bool {
    if (!isCjk(before) and !isCjk(after)) return false;
    if (before == ' ' or after == ' ') return false;
    // Closing marks and small kana never start a line, and opening marks
    // never end one.
    const never_first = [_]u21{
        '、',
        '。',
        '，',
        '．',
        '：',
        '；',
        '！',
        '？',
        '）',
        '］',
        '｝',
        '〉',
        '》',
        '」',
        '』',
        '】',
        '〕',
        'ー',
        '々',
        '・',
        'ぁ',
        'ぃ',
        'ぅ',
        'ぇ',
        'ぉ',
        'っ',
        'ゃ',
        'ゅ',
        'ょ',
        'ァ',
        'ィ',
        'ゥ',
        'ェ',
        'ォ',
        'ッ',
        'ャ',
        'ュ',
        'ョ',
        '’',
        '”',
        '…',
        ')',
        ']',
        '}',
        ',',
        '.',
        ':',
        ';',
        '!',
        '?',
        '%',
    };
    const never_last = [_]u21{ '（', '［', '｛', '〈', '《', '「', '『', '【', '〔', '‘', '“', '(', '[', '{' };
    return std.mem.indexOfScalar(u21, &never_first, after) == null and
        std.mem.indexOfScalar(u21, &never_last, before) == null;
}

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

test "clusters are one character" {
    const cases = [_]struct { []const u8, u2 }{
        .{ "e\u{301}", 1 }, // e with a combining accent
        .{ "👨‍👩‍👧‍👦", 2 }, // family, joined
        .{ "👍🏽", 2 }, // skin tone
        .{ "🇨🇭", 2 }, // flag
        .{ "❤️", 2 }, // heart with the emoji selector
        .{ "❤", 1 },
        .{ "1️⃣", 2 }, // keycap
        .{ "한", 2 }, // Hangul from separate letters
        .{ "क्षि", 2 }, // conjunct with a vowel sign
        .{ "\r\n", 0 },
    };
    for (cases) |case| {
        var it = graphemes(case[0]);
        const g = it.next().?;
        try std.testing.expectEqualStrings(case[0], g.bytes);
        try std.testing.expectEqual(case[1], g.width);
        try std.testing.expectEqual(null, it.next());
    }
}

test "the cursor steps over whole clusters" {
    const s = "a👨‍👩‍👧é🇨🇭🇫🇷b\nc";
    var forward: [16]usize = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i < s.len) : (n += 1) {
        forward[n] = i;
        i = nextBoundary(s, i);
    }
    try std.testing.expectEqual(8, n);
    while (n > 0) {
        n -= 1;
        i = prevBoundary(s, i);
        try std.testing.expectEqual(forward[n], i);
    }
    try std.testing.expectEqual(0, prevBoundary(s, 0));
    try std.testing.expectEqual(s.len, nextBoundary(s, s.len));
}

fn expectWrap(expected: []const []const u8, text: []const u8, w: u16, options: WrapOptions) !void {
    var it = wrapWith(text, w, options);
    for (expected) |line| {
        const got = it.next() orelse return error.TooFewLines;
        const hyphenated = std.mem.endsWith(u8, line, "~");
        try std.testing.expectEqualStrings(if (hyphenated) line[0 .. line.len - 1] else line, got);
        try std.testing.expectEqual(hyphenated, it.hyphen);
    }
    try std.testing.expectEqual(null, it.next());
}

test "wrap always advances, even with no room" {
    try expectWrap(&.{ "世", "界" }, "世界", 1, .{});
    try expectWrap(&.{ "a", "世", "b" }, "a世b", 1, .{});
}

test "wrap between CJK characters, but not before a closing mark" {
    try expectWrap(&.{ "日本", "語の", "文。" }, "日本語の文。", 4, .{});
    try expectWrap(&.{ "これは", "「本」" }, "これは「本」", 8, .{});
    try expectWrap(&.{ "use 日", "本語" }, "use 日本語", 6, .{});
}

test "wrap after hyphens and at soft hyphens" {
    try expectWrap(&.{ "well-", "known" }, "well-known", 7, .{});
    try expectWrap(&.{ "run", "-v" }, "run -v", 4, .{});
    // `~` stands for the hyphen the caller draws.
    try expectWrap(&.{ "termi~", "nal" }, "termi\u{ad}nal", 6, .{});
    try expectWrap(&.{ "abcd~", "efgh~", "ij" }, "abcdefghij", 5, .{ .hyphenate = true });
    try expectWrap(&.{ "abcde", "fghij" }, "abcdefghij", 5, .{});
}

test "wrap handles carriage returns" {
    try expectWrap(&.{ "ab", "cd" }, "ab\r\ncd", 9, .{});
}

test "wrapped lines fit and lose nothing but spaces" {
    var prng = std.Random.DefaultPrng.init(7);
    const random = prng.random();
    const pieces = [_][]const u8{ "a", "bc", " ", "  ", "-", "世", "。", "「", "é", "👍🏽", "\n", "\u{ad}", "\u{301}", "\xff" };
    for (0..3000) |_| {
        var storage: [128]u8 = undefined;
        var len: usize = 0;
        for (0..random.uintLessThan(usize, 24)) |_| {
            const piece = pieces[random.uintLessThan(usize, pieces.len)];
            @memcpy(storage[len..][0..piece.len], piece);
            len += piece.len;
        }
        const text = storage[0..len];
        const w = random.intRangeAtMost(u16, 1, 9);
        var it = wrapWith(text, w, .{ .hyphenate = random.boolean() });
        var lines: usize = 0;
        while (it.next()) |line| {
            lines += 1;
            try std.testing.expect(lines <= len);
            // Only a character that can never fit may exceed the width.
            if (width(line) + @intFromBool(it.hyphen) > w) {
                var visible: usize = 0;
                var clusters = graphemes(line);
                while (clusters.next()) |g| visible += @intFromBool(g.width > 0);
                try std.testing.expectEqual(1, visible);
            }
        }
        try std.testing.expectEqual(len, it.i);
    }
}
