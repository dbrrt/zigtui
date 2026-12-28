//! The order in which text that runs from right to left is drawn, by the
//! rules of Unicode annex 9.
//!
//! Everything here works on one line of clusters, each standing for its first
//! codepoint. The invisible marks that set a direction are left out, since
//! they have no cell on the screen.

const std = @import("std");
const text_mod = @import("text.zig");
const unicode = @import("unicode.zig");

const Class = unicode.BidiClass;

pub const Direction = enum { ltr, rtl };

/// Longer lines stay in the order they are stored in.
pub const max_units = 1024;

pub fn classOf(cp: u21) Class {
    if (cp >= 'a' and cp <= 'z' or cp >= 'A' and cp <= 'Z') return .l;
    return text_mod.lookup(&unicode.bidi_classes, cp) orelse .l;
}

/// Whether a character makes a line need ordering.
pub fn isRtl(cp: u21) bool {
    if (cp < 0x590) return false;
    return switch (classOf(cp)) {
        .r, .al, .an => true,
        else => false,
    };
}

pub fn hasRtl(content: []const u8) bool {
    for (content, 0..) |byte, i| {
        // The first right-to-left letter is U+0590.
        if (byte < 0xd6) continue;
        const n = std.unicode.utf8ByteSequenceLength(byte) catch continue;
        if (i + n > content.len) return false;
        if (isRtl(std.unicode.utf8Decode(content[i..][0..n]) catch continue)) return true;
    }
    return false;
}

/// The direction of the first letter, or null without letters.
pub fn directionOf(content: []const u8) ?Direction {
    var it = text_mod.codepoints(content);
    while (it.next()) |c| switch (classOf(c.cp)) {
        .l => return .ltr,
        .r, .al => return .rtl,
        else => {},
    };
    return null;
}

/// The direction of the paragraph around `index`.
pub fn paragraphDirection(content: []const u8, index: usize) ?Direction {
    const start = if (std.mem.lastIndexOfScalar(u8, content[0..index], '\n')) |nl| nl + 1 else 0;
    const end = std.mem.indexOfScalarPos(u8, content, index, '\n') orelse content.len;
    return directionOf(content[start..end]);
}

fn mirrorOf(cp: u21) ?unicode.Mirrored {
    var low: usize = 0;
    var high: usize = unicode.mirrored.len;
    while (low < high) {
        const mid = low + (high - low) / 2;
        const entry = unicode.mirrored[mid];
        if (entry.cp == cp) return entry;
        if (cp < entry.cp) high = mid else low = mid + 1;
    }
    return null;
}

/// What to draw for a character in right-to-left text, such as ) for (.
pub fn mirrored(cp: u21) ?u21 {
    return if (mirrorOf(cp)) |entry| entry.other else null;
}

/// One line. Add its characters with `append`, then call `resolve`.
pub const Line = struct {
    len: usize = 0,
    cps: [max_units]u21 = undefined,
    /// Odd for right to left.
    levels: [max_units]u8 = undefined,
    /// The characters from left to right, as they were added.
    order: [max_units]u16 = undefined,
    base: Direction = .ltr,

    /// Returns false when the line is full.
    pub fn append(self: *Line, cp: u21) bool {
        if (self.len == max_units) return false;
        self.cps[self.len] = cp;
        self.len += 1;
        return true;
    }

    /// Works out the levels and the order. The first letter sets the base
    /// direction when none is given.
    pub fn resolve(self: *Line, base: ?Direction) void {
        const n = self.len;
        var original: [max_units]Class = undefined;
        for (self.cps[0..n], original[0..n]) |cp, *class| class.* = classOf(cp);
        self.base = base orelse for (original[0..n]) |class| {
            if (class == .l) break .ltr;
            if (class == .r or class == .al) break .rtl;
        } else .ltr;
        var classes = original;
        const own: Class = if (self.base == .rtl) .r else .l;
        weak(classes[0..n], own);
        self.brackets(classes[0..n], original[0..n], own);
        neutral(classes[0..n], own);

        const level: u8 = @intFromBool(self.base == .rtl);
        for (classes[0..n], self.levels[0..n]) |class, *out| out.* = if (level == 0) switch (class) {
            .r => 1,
            .an, .en => 2,
            else => 0,
        } else switch (class) {
            .l, .an, .en => 2,
            else => 1,
        };
        // Blanks at the end, and before a tab, belong to the base direction.
        var trailing = true;
        var i = n;
        while (i > 0) {
            i -= 1;
            switch (original[i]) {
                .b, .s => trailing = true,
                .ws, .bn => {},
                else => trailing = false,
            }
            if (trailing) self.levels[i] = level;
        }
        self.reorder();
    }

    /// Turns around every run at or above a level, from the highest down.
    fn reorder(self: *Line) void {
        const levels = self.levels[0..self.len];
        const order = self.order[0..self.len];
        for (order, 0..) |*at, i| at.* = @intCast(i);
        var level: u8 = 2;
        while (level > 0) : (level -= 1) {
            var i: usize = 0;
            while (i < levels.len) {
                if (levels[i] < level) {
                    i += 1;
                    continue;
                }
                const start = i;
                while (i < levels.len and levels[i] >= level) i += 1;
                // At level 1 the runs of level 2 inside are turned already.
                std.mem.reverse(u16, order[start..i]);
            }
        }
    }

    /// Rules W1 to W7.
    fn weak(classes: []Class, own: Class) void {
        var before = own;
        for (classes) |*class| {
            if (class.* == .nsm) class.* = before;
            before = class.*;
        }
        var strong = own;
        for (classes) |*class| switch (class.*) {
            .l, .r => strong = class.*,
            .al => {
                strong = .al;
                class.* = .al;
            },
            .en => if (strong == .al) {
                class.* = .an;
            },
            else => {},
        };
        for (classes) |*class| if (class.* == .al) {
            class.* = .r;
        };
        for (classes, 0..) |*class, i| {
            if (i == 0 or i + 1 == classes.len) continue;
            const side = classes[i - 1];
            if (side != classes[i + 1]) continue;
            if (class.* == .es and side == .en or class.* == .cs and (side == .en or side == .an)) class.* = side;
        }
        var i: usize = 0;
        while (i < classes.len) {
            if (classes[i] != .et) {
                i += 1;
                continue;
            }
            const start = i;
            while (i < classes.len and classes[i] == .et) i += 1;
            const by_number = start > 0 and classes[start - 1] == .en or i < classes.len and classes[i] == .en;
            if (by_number) @memset(classes[start..i], .en);
        }
        strong = own;
        for (classes) |*class| switch (class.*) {
            .es, .et, .cs => class.* = .on,
            .l, .r => strong = class.*,
            .en => if (strong == .l) {
                class.* = .l;
            },
            else => {},
        };
    }

    fn sideOf(class: Class) ?Class {
        return switch (class) {
            .l => .l,
            .r, .en, .an => .r,
            else => null,
        };
    }

    /// Rule N0: both brackets of a pair go the same way.
    fn brackets(self: *Line, classes: []Class, original: []const Class, own: Class) void {
        const Open = struct { close: u21, at: u16 };
        var stack: [63]Open = undefined;
        var depth: usize = 0;
        // Where the bracket that opens at each place closes.
        var closes: [max_units]u16 = @splat(0);
        for (classes, 0..) |class, i| {
            if (class != .on) continue;
            const entry = mirrorOf(self.cps[i]) orelse continue;
            switch (entry.bracket) {
                .none => {},
                .open => {
                    if (depth == stack.len) break;
                    stack[depth] = .{ .close = canonical(entry.other), .at = @intCast(i) };
                    depth += 1;
                },
                .close => {
                    var k = depth;
                    while (k > 0) {
                        k -= 1;
                        if (stack[k].close != canonical(self.cps[i])) continue;
                        closes[stack[k].at] = @intCast(i);
                        depth = k;
                        break;
                    }
                },
            }
        }
        var before = own;
        for (0..classes.len) |i| {
            const end = closes[i];
            if (end > 0) {
                var found: ?Class = null;
                for (classes[i + 1 .. end]) |class| {
                    const side = sideOf(class) orelse continue;
                    found = side;
                    if (side == own) break;
                }
                if (found) |side| {
                    const to = if (side == own) own else before;
                    for ([_]usize{ i, end }) |at| {
                        classes[at] = to;
                        for (at + 1..classes.len) |k| {
                            if (original[k] != .nsm) break;
                            classes[k] = to;
                        }
                    }
                }
            }
            if (sideOf(classes[i])) |side| before = side;
        }
    }

    /// Two brackets have a twin that counts as the same.
    fn canonical(cp: u21) u21 {
        return switch (cp) {
            0x2329 => 0x3008,
            0x232a => 0x3009,
            else => cp,
        };
    }

    /// Rules N1 and N2.
    fn neutral(classes: []Class, own: Class) void {
        var before = own;
        var i: usize = 0;
        while (i < classes.len) {
            if (sideOf(classes[i])) |side| {
                before = side;
                i += 1;
                continue;
            }
            const start = i;
            while (i < classes.len and sideOf(classes[i]) == null) i += 1;
            const after = if (i < classes.len) sideOf(classes[i]).? else own;
            @memset(classes[start..i], if (before == after) before else own);
        }
    }
};

/// The place one character to the left or right on the screen of `index`, a
/// boundary in the one line `content`. Null when that leaves the line.
pub fn step(content: []const u8, index: usize, right: bool) ?usize {
    var line: Line = .{};
    var offsets: [max_units]u32 = undefined;
    var it = text_mod.graphemes(content);
    var here: usize = 0;
    while (it.next()) |g| {
        if (g.offset <= index) here = line.len;
        offsets[@min(line.len, max_units - 1)] = @intCast(g.offset);
        if (!line.append(g.cp)) return plainStep(content, index, right);
    }
    // The place after the last character counts as one more.
    if (index >= content.len) here = line.len;
    offsets[@min(line.len, max_units - 1)] = @intCast(content.len);
    if (!line.append(' ')) return plainStep(content, index, right);
    line.resolve(directionOf(content));
    const order = line.order[0..line.len];
    const at = std.mem.indexOfScalar(u16, order, @intCast(here)).?;
    if (if (right) at + 1 == order.len else at == 0) return null;
    return offsets[order[if (right) at + 1 else at - 1]];
}

fn plainStep(content: []const u8, index: usize, right: bool) ?usize {
    if (if (right) index >= content.len else index == 0) return null;
    return if (right) text_mod.nextBoundary(content, index) else text_mod.prevBoundary(content, index);
}

const testing = std.testing;

fn expectOrder(expected: []const u8, stored: []const u8, base: ?Direction) !void {
    var line: Line = .{};
    var it = text_mod.codepoints(stored);
    while (it.next()) |c| try testing.expect(line.append(c.cp));
    line.resolve(base);
    var out: [256]u8 = undefined;
    var len: usize = 0;
    for (line.order[0..line.len]) |i| {
        const cp = if (line.levels[i] % 2 == 1) mirrored(line.cps[i]) orelse line.cps[i] else line.cps[i];
        len += try std.unicode.utf8Encode(cp, out[len..]);
    }
    try testing.expectEqualStrings(expected, out[0..len]);
}

test "words run right to left and numbers do not" {
    try expectOrder("abc", "abc", null);
    // Escaped, since editors turn these around too: alef bet gimel.
    try expectOrder("\u{5d2}\u{5d1}\u{5d0}", "\u{5d0}\u{5d1}\u{5d2}", null);
    try expectOrder("ab \u{5d1}\u{5d0} cd", "ab \u{5d0}\u{5d1} cd", null);
    try expectOrder("12 \u{5d1}\u{5d0}", "\u{5d0}\u{5d1} 12", null);
    try expectOrder("!cd \u{5d1}\u{5d0}", "\u{5d0}\u{5d1} cd!", null);
    try expectOrder("\u{5d1}\u{5d0} cd!", "\u{5d0}\u{5d1} cd!", .ltr);
}

test "brackets turn around with their text" {
    try expectOrder("(\u{5d1}) \u{5d0}", "\u{5d0} (\u{5d1})", null);
    try expectOrder("a (\u{5d1}\u{5d0}) b", "a (\u{5d0}\u{5d1}) b", null);
}

test "a step goes to the neighbour on the screen" {
    // Shown as "ab " and then bet, alef.
    const line = "ab \u{5d0}\u{5d1}";
    try testing.expectEqual(3 + 2, step(line, 2, true));
    try testing.expectEqual(3, step(line, 5, true));
    try testing.expectEqual(line.len, step(line, 3, true));
    try testing.expectEqual(null, step(line, line.len, true));
    // In a right-to-left line the end is on the left.
    try testing.expectEqual(null, step("\u{5d0}\u{5d1}", 4, false));
    try testing.expectEqual(4, step("\u{5d0}\u{5d1}", 2, false));
    try testing.expectEqual(null, step("\u{5d0}\u{5d1}", 0, true));
}
