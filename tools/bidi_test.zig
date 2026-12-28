//! Checks the order of right-to-left text against the Unicode Consortium's
//! own test file, without the cases that use direction marks.

const std = @import("std");
const zui = @import("zui");

test "levels and order match BidiCharacterTest.txt" {
    var lines = std.mem.splitScalar(u8, @embedFile("data/BidiCharacterTest.txt"), '\n');
    var cases: usize = 0;
    var failed: usize = 0;
    while (lines.next()) |raw| {
        const row = std.mem.trim(u8, raw, " \r");
        if (row.len == 0 or row[0] == '#') continue;
        cases += 1;
        var fields = std.mem.splitScalar(u8, row, ';');
        var line: zui.bidi.Line = .{};
        var cps = std.mem.tokenizeScalar(u8, fields.next().?, ' ');
        while (cps.next()) |cp| _ = line.append(try std.fmt.parseInt(u21, cp, 16));
        const base = fields.next().?;
        line.resolve(switch (base[0]) {
            '0' => .ltr,
            '1' => .rtl,
            else => null,
        });
        _ = fields.next();
        var same = true;
        var levels = std.mem.tokenizeScalar(u8, fields.next().?, ' ');
        for (line.levels[0..line.len]) |level| same = same and level == try std.fmt.parseInt(u8, levels.next().?, 10);
        var order = std.mem.tokenizeScalar(u8, fields.next().?, ' ');
        for (line.order[0..line.len]) |at| same = same and at == try std.fmt.parseInt(u16, order.next().?, 10);
        if (same) continue;
        failed += 1;
        if (failed < 6) std.debug.print("{s}\n  got {any}\n", .{ row, line.levels[0..line.len] });
    }
    try std.testing.expectEqual(0, failed);
    try std.testing.expect(cases > 1000);
}
