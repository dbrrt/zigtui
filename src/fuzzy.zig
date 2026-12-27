//! Finds names from a few of their letters, as in `opfi` for "Open file".

const std = @import("std");

/// Bytes of a name that are looked at.
pub const max_length = 256;

pub const Match = struct {
    /// Higher is better. Only good to compare names for one query.
    score: i32 = 0,
    /// The bytes of the name that the query stands for.
    marks: std.StaticBitSet(max_length) = .initEmpty(),
};

/// Looks for the letters of `query` in `name`, in order and in either case
/// for ASCII. Spaces in the query do not count. Letters that start a word or
/// follow each other make a better match.
pub fn match(query: []const u8, name: []const u8) ?Match {
    const candidate = name[0..@min(name.len, max_length)];
    var best: ?Match = null;
    for (0..candidate.len + 1) |start| {
        for ([_]bool{ false, true }) |by_word| {
            const found = from(query, candidate, start, by_word) orelse continue;
            if (best == null or found.score > best.?.score) best = found;
        }
    }
    if (best) |*b| b.score -= @intCast(candidate.len / 8);
    return best;
}

fn from(query: []const u8, name: []const u8, start: usize, by_word: bool) ?Match {
    var out: Match = .{};
    var at = start;
    var last: ?usize = null;
    for (query) |wanted| {
        if (wanted == ' ') continue;
        const next = at < name.len and same(name[at], wanted);
        // The first letter has to be at the start: each start gets a turn.
        const i = if (next) at else if (last == null) return null else find(name, at, wanted, by_word) orelse return null;
        out.marks.set(i);
        out.score += 1;
        if (startsWord(name, i)) out.score += 8;
        if (last) |l| {
            if (i == l + 1) out.score += 6 else out.score -= @intCast(@min(i - l, 6) / 2);
        }
        last = i;
        at = i + 1;
    }
    // An empty query fits anything.
    return if (last == null and start > 0) null else out;
}

fn same(a: u8, b: u8) bool {
    return std.ascii.toLower(a) == std.ascii.toLower(b);
}

fn startsWord(name: []const u8, i: usize) bool {
    if (i == 0) return true;
    const before = name[i - 1];
    if (before >= 0x80) return false;
    return !std.ascii.isAlphanumeric(before) or (std.ascii.isLower(before) and std.ascii.isUpper(name[i]));
}

fn find(name: []const u8, at: usize, wanted: u8, by_word: bool) ?usize {
    var any: ?usize = null;
    for (at..name.len) |i| {
        if (!same(name[i], wanted)) continue;
        if (!by_word or startsWord(name, i)) return i;
        if (any == null) any = i;
    }
    return any;
}

test "letters are found in order, and better places win" {
    const testing = std.testing;
    try testing.expect(match("opfi", "Open file") != null);
    try testing.expect(match("fo", "Open file") == null);
    try testing.expect(match("", "Open file") != null);
    try testing.expect(match("x", "") == null);
    try testing.expect(match("of", "Open file").?.score > match("of", "Turn off").?.score - 8);
    try testing.expect(match("sf", "Save file").?.score > match("sf", "Transfer").?.score);
    try testing.expect(match("save", "Save").?.score > match("save", "Save everything there is").?.score);
    const marks = match("o f", "Open file").?.marks;
    try testing.expect(marks.isSet(0) and marks.isSet(5) and marks.count() == 2);
}
