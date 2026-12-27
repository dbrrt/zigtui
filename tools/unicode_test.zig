//! Checks grapheme clusters against the Unicode Consortium's own test file.

const std = @import("std");
const zui = @import("zui");

test "grapheme clusters match GraphemeBreakTest.txt" {
    var lines = std.mem.splitScalar(u8, @embedFile("data/GraphemeBreakTest.txt"), '\n');
    var cases: usize = 0;
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw[0 .. std.mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        cases += 1;

        var text: [128]u8 = undefined;
        var len: usize = 0;
        var breaks: [32]usize = undefined;
        var count: usize = 0;
        var fields = std.mem.tokenizeScalar(u8, line, ' ');
        while (fields.next()) |field| {
            if (std.mem.eql(u8, field, "÷")) {
                breaks[count] = len;
                count += 1;
            } else if (!std.mem.eql(u8, field, "×")) {
                len += try std.unicode.utf8Encode(try std.fmt.parseInt(u21, field, 16), text[len..]);
            }
        }

        var it = zui.text.graphemes(text[0..len]);
        var i: usize = 0;
        while (it.next()) |g| : (i += 1) {
            errdefer std.debug.print("in {s}\n", .{line});
            try std.testing.expect(i < count);
            try std.testing.expectEqual(breaks[i], g.offset);
        }
        try std.testing.expectEqual(count - 1, i);
    }
    try std.testing.expect(cases > 700);
}
