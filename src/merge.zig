//! Three-way merge of texts, by line.

const std = @import("std");
const diff = @import("diff.zig");

const Allocator = std.mem.Allocator;
const Lines = []const []const u8;

/// Lines that belong together.
pub const Chunk = struct {
    kind: Kind,
    base: Lines,
    ours: Lines,
    theirs: Lines,

    pub const Kind = enum {
        same,
        /// Only we changed it.
        ours,
        /// Only they changed it.
        theirs,
        /// Both made the same change.
        both,
        conflict,
    };
};

pub const Merge = struct {
    arena: std.heap.ArenaAllocator,
    chunks: []const Chunk,
    conflicts: usize,

    /// Merges two texts that come from `base`. The result points into all
    /// three.
    pub fn init(gpa: Allocator, base_text: []const u8, ours_text: []const u8, theirs_text: []const u8) Allocator.Error!Merge {
        var arena: std.heap.ArenaAllocator = .init(gpa);
        errdefer arena.deinit();
        const a = arena.allocator();
        const base = try diff.splitLines(a, base_text);
        const ours = try diff.splitLines(a, ours_text);
        const theirs = try diff.splitLines(a, theirs_text);
        const in_ours = try places(a, base, ours);
        const in_theirs = try places(a, base, theirs);

        var chunks: std.ArrayList(Chunk) = .empty;
        var conflicts: usize = 0;
        var b: usize = 0;
        var o: usize = 0;
        var t: usize = 0;
        while (b < base.len or o < ours.len or t < theirs.len) {
            // Lines that are still there in both.
            var n: usize = 0;
            while (b + n < base.len and in_ours[b + n] == o + n and in_theirs[b + n] == t + n) n += 1;
            if (n > 0) {
                try chunks.append(a, .{ .kind = .same, .base = base[b..][0..n], .ours = ours[o..][0..n], .theirs = theirs[t..][0..n] });
                b += n;
                o += n;
                t += n;
                continue;
            }
            // Up to the next such line.
            var end = b;
            while (end < base.len and (in_ours[end] == null or in_theirs[end] == null)) end += 1;
            const o_end = if (end < base.len) in_ours[end].? else ours.len;
            const t_end = if (end < base.len) in_theirs[end].? else theirs.len;
            var chunk: Chunk = .{ .kind = .conflict, .base = base[b..end], .ours = ours[o..o_end], .theirs = theirs[t..t_end] };
            if (equal(chunk.ours, chunk.theirs)) {
                chunk.kind = .both;
            } else if (equal(chunk.ours, chunk.base)) {
                chunk.kind = .theirs;
            } else if (equal(chunk.theirs, chunk.base)) {
                chunk.kind = .ours;
            } else conflicts += 1;
            try chunks.append(a, chunk);
            b = end;
            o = o_end;
            t = t_end;
        }
        const all = try chunks.toOwnedSlice(a);
        return .{ .arena = arena, .chunks = all, .conflicts = conflicts };
    }

    pub fn deinit(self: *Merge) void {
        self.arena.deinit();
        self.* = undefined;
    }

    /// Where each line of `base` is in `other`, or null when it is gone.
    fn places(a: Allocator, base: Lines, other: Lines) Allocator.Error![]?usize {
        const out = try a.alloc(?usize, base.len);
        const edits = try diff.compare(a, base, other);
        var b: usize = 0;
        var o: usize = 0;
        for (edits) |edit| switch (edit) {
            .keep => {
                out[b] = o;
                b += 1;
                o += 1;
            },
            .remove => {
                out[b] = null;
                b += 1;
            },
            .add => o += 1,
        };
        return out;
    }

    fn equal(a: Lines, b: Lines) bool {
        if (a.len != b.len) return false;
        for (a, b) |x, y| if (!std.mem.eql(u8, x, y)) return false;
        return true;
    }
};

test "changes on one side are taken and those on both conflict" {
    const testing = std.testing;
    var merge = try Merge.init(testing.allocator, "a\nb\nc\nd\ne\n", "a\nB\nc\nd\nE1\n", "a\nb\nc\nx\nd\nE2\n");
    defer merge.deinit();
    const kinds = [_]Chunk.Kind{ .same, .ours, .same, .theirs, .same, .conflict };
    try testing.expectEqual(kinds.len, merge.chunks.len);
    for (kinds, merge.chunks) |kind, chunk| try testing.expectEqual(kind, chunk.kind);
    try testing.expectEqualStrings("x", merge.chunks[3].theirs[0]);
    try testing.expectEqual(0, merge.chunks[3].base.len);
    try testing.expectEqual(1, merge.conflicts);

    var same = try Merge.init(testing.allocator, "", "new\n", "new\n");
    defer same.deinit();
    try testing.expectEqual(.both, same.chunks[0].kind);
    var none = try Merge.init(testing.allocator, "", "", "");
    defer none.deinit();
    try testing.expectEqual(0, none.chunks.len);
}
