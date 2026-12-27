//! Differences between two texts, line by line, by Myers' algorithm.
//!
//! `unified` writes them in the format of `diff -u` and git, which
//! `DiffView` draws. Do this in `update`, not in `view`: it allocates.

const std = @import("std");

const Allocator = std.mem.Allocator;

pub const Edit = enum { keep, remove, add };

/// Past this many changes the differing part is given as removed and added
/// as a whole. It bounds the memory to a few megabytes.
const max_changes = 1000;

/// The steps from `old` to `new`. The caller owns the result.
pub fn compare(gpa: Allocator, old: []const []const u8, new: []const []const u8) Allocator.Error![]Edit {
    var head: usize = 0;
    while (head < old.len and head < new.len and std.mem.eql(u8, old[head], new[head])) head += 1;
    var tail: usize = 0;
    while (tail < old.len - head and tail < new.len - head and
        std.mem.eql(u8, old[old.len - 1 - tail], new[new.len - 1 - tail])) tail += 1;

    var edits: std.ArrayList(Edit) = .empty;
    errdefer edits.deinit(gpa);
    try edits.appendNTimes(gpa, .keep, head);
    try middle(gpa, old[head .. old.len - tail], new[head .. new.len - tail], &edits);
    try edits.appendNTimes(gpa, .keep, tail);
    return edits.toOwnedSlice(gpa);
}

fn middle(gpa: Allocator, a: []const []const u8, b: []const []const u8, edits: *std.ArrayList(Edit)) Allocator.Error!void {
    const n: isize = @intCast(a.len);
    const m: isize = @intCast(b.len);
    const limit: usize = @min(a.len + b.len, max_changes);
    const zero: isize = @intCast(limit + 1);
    // reach[zero + k] is how far into `a` diagonal k gets.
    const reach = try gpa.alloc(isize, 2 * limit + 3);
    defer gpa.free(reach);
    @memset(reach, 0);
    // `reach` before each round d, from diagonal -d-1 to d+1.
    var trace: std.ArrayList(isize) = .empty;
    defer trace.deinit(gpa);

    const rounds = for (0..limit + 1) |d| {
        try trace.appendSlice(gpa, reach[@intCast(zero - @as(isize, @intCast(d)) - 1)..][0 .. 2 * d + 3]);
        const last: isize = @intCast(d);
        var k = -last;
        while (k <= last) : (k += 2) {
            var x = if (goesDown(reach, zero, k, last)) reach[@intCast(zero + k + 1)] else reach[@intCast(zero + k - 1)] + 1;
            while (x < n and x - k < m and std.mem.eql(u8, a[@intCast(x)], b[@intCast(x - k)])) x += 1;
            reach[@intCast(zero + k)] = x;
            if (x >= n and x - k >= m) break;
        } else continue;
        break d;
    } else {
        try edits.appendNTimes(gpa, .remove, a.len);
        return edits.appendNTimes(gpa, .add, b.len);
    };

    // Walk back from the end, then turn it around.
    const start = edits.items.len;
    var x = n;
    var y = m;
    var d = rounds;
    while (true) : (d -= 1) {
        // Round d starts after 3 + 5 + ... entries.
        const saved = trace.items[d * (d + 2) ..][0 .. 2 * d + 3];
        const last: isize = @intCast(d);
        const k = x - y;
        const down = goesDown(saved, last + 1, k, last);
        const from_x = if (d == 0) 0 else if (down) saved[@intCast(last + 1 + k + 1)] else saved[@intCast(last + 1 + k - 1)];
        const from_y = if (d == 0) 0 else from_x - (if (down) k + 1 else k - 1);
        while (x > from_x and y > from_y) : ({
            x -= 1;
            y -= 1;
        }) try edits.append(gpa, .keep);
        if (d == 0) break;
        try edits.append(gpa, if (down) .add else .remove);
        x = from_x;
        y = from_y;
    }
    std.mem.reverse(Edit, edits.items[start..]);
}

fn goesDown(reach: []const isize, zero: isize, k: isize, last: isize) bool {
    return k == -last or (k != last and reach[@intCast(zero + k - 1)] < reach[@intCast(zero + k + 1)]);
}

pub const Options = struct {
    old_name: []const u8 = "a",
    new_name: []const u8 = "b",
    /// Unchanged lines around each change.
    context: usize = 3,
};

/// The differences in unified format, empty when there are none. The caller
/// owns the result. A missing newline at the end is not reported.
pub fn unified(gpa: Allocator, old_text: []const u8, new_text: []const u8, options: Options) Allocator.Error![]u8 {
    const old = try splitLines(gpa, old_text);
    defer gpa.free(old);
    const new = try splitLines(gpa, new_text);
    defer gpa.free(new);
    const edits = try compare(gpa, old, new);
    defer gpa.free(edits);

    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    write(&out.writer, old, new, edits, options) catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

/// The lines of a text. The caller owns the result, which points into
/// `text`.
pub fn splitLines(gpa: Allocator, text: []const u8) Allocator.Error![][]const u8 {
    var lines: std.ArrayList([]const u8) = .empty;
    errdefer lines.deinit(gpa);
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line| {
        if (it.index == null and line.len == 0) break;
        try lines.append(gpa, line);
    }
    return lines.toOwnedSlice(gpa);
}

fn write(w: *std.Io.Writer, old: []const []const u8, new: []const []const u8, edits: []const Edit, options: Options) std.Io.Writer.Error!void {
    var x: usize = 0;
    var y: usize = 0;
    var i: usize = 0;
    var any = false;
    while (i < edits.len) {
        // Up to the next change, then back by the context.
        const change = std.mem.indexOfNonePos(Edit, edits, i, &.{.keep}) orelse return;
        const lead = @min(options.context, change - i);
        x += change - i - lead;
        y += change - i - lead;
        const start = change - lead;
        // The hunk ends where only unchanged lines follow for long enough.
        var end = change;
        var quiet: usize = 0;
        while (end < edits.len) : (end += 1) {
            quiet = if (edits[end] == .keep) quiet + 1 else 0;
            if (quiet > options.context * 2) break;
        }
        end = if (end < edits.len) end + 1 - quiet + options.context else edits.len - (quiet -| options.context);

        var removed: usize = 0;
        var added: usize = 0;
        for (edits[start..end]) |edit| {
            removed += @intFromBool(edit != .add);
            added += @intFromBool(edit != .remove);
        }
        if (!any) try w.print("--- {s}\n+++ {s}\n", .{ options.old_name, options.new_name });
        any = true;
        try w.print("@@ -{d},{d} +{d},{d} @@\n", .{ x + @intFromBool(removed > 0), removed, y + @intFromBool(added > 0), added });
        for (edits[start..end]) |edit| {
            switch (edit) {
                .keep => try w.print(" {s}\n", .{old[x]}),
                .remove => try w.print("-{s}\n", .{old[x]}),
                .add => try w.print("+{s}\n", .{new[y]}),
            }
            x += @intFromBool(edit != .add);
            y += @intFromBool(edit != .remove);
        }
        i = end;
    }
}

const testing = std.testing;

test "a unified diff" {
    const got = try unified(testing.allocator, "a\nb\nc\nd\ne\nf\ng\nh\ni\n", "a\nB\nc\nd\ne\nf\ng\nh\ni\nj\n", .{ .context = 1 });
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(
        \\--- a
        \\+++ b
        \\@@ -1,3 +1,3 @@
        \\ a
        \\-b
        \\+B
        \\ c
        \\@@ -9,1 +9,2 @@
        \\ i
        \\+j
        \\
    , got);
    const none = try unified(testing.allocator, "a\nb", "a\nb\n", .{});
    defer testing.allocator.free(none);
    try testing.expectEqualStrings("", none);
    const from_nothing = try unified(testing.allocator, "", "x", .{});
    defer testing.allocator.free(from_nothing);
    try testing.expectEqualStrings("--- a\n+++ b\n@@ -0,0 +1,1 @@\n+x\n", from_nothing);
}

test "edits turn the old lines into the new ones, and few are needed" {
    const gpa = testing.allocator;
    var random: std.Random.DefaultPrng = .init(7);
    const words = [_][]const u8{ "a", "b", "c" };
    for (0..300) |_| {
        var old: [12][]const u8 = undefined;
        var new: [12][]const u8 = undefined;
        const n = random.random().uintAtMost(usize, old.len);
        const m = random.random().uintAtMost(usize, new.len);
        for (old[0..n]) |*w| w.* = words[random.random().uintLessThan(usize, 3)];
        for (new[0..m]) |*w| w.* = words[random.random().uintLessThan(usize, 3)];
        const edits = try compare(gpa, old[0..n], new[0..m]);
        defer gpa.free(edits);
        var x: usize = 0;
        var y: usize = 0;
        var kept: usize = 0;
        for (edits) |edit| {
            if (edit == .keep) {
                try testing.expectEqualStrings(old[x], new[y]);
                kept += 1;
            }
            x += @intFromBool(edit != .add);
            y += @intFromBool(edit != .remove);
        }
        try testing.expectEqual(n, x);
        try testing.expectEqual(m, y);
        try testing.expectEqual(longestCommon(old[0..n], new[0..m]), kept);
    }
}

fn longestCommon(a: []const []const u8, b: []const []const u8) usize {
    var row: [13]usize = @splat(0);
    for (a) |x| {
        var diagonal: usize = 0;
        for (b, 1..) |y, j| {
            const above = row[j];
            row[j] = if (std.mem.eql(u8, x, y)) diagonal + 1 else @max(above, row[j - 1]);
            diagonal = above;
        }
    }
    return row[b.len];
}

test "very different texts are replaced as a whole" {
    const gpa = testing.allocator;
    const old: [1200][]const u8 = @splat("a");
    const new: [1200][]const u8 = @splat("b");
    const edits = try compare(gpa, &old, &new);
    defer gpa.free(edits);
    try testing.expectEqual(2400, edits.len);
}
