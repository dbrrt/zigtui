//! `StickyContext`: the heads of the blocks that the first line on screen is
//! in, such as its function and its loop. It goes on top of a `CodeView`.

const syntax = @import("../syntax.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
pub const StickyContext = struct {
    content: []const u8 = "",
    /// The first line on screen, counted from zero: the `scroll` of the view
    /// below.
    line: usize = 0,
    /// The innermost ones are shown when there are more.
    max_rows: u16 = 3,
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    line_numbers: bool = true,
    first_line: usize = 1,
    tab_width: u16 = 4,
    opened: ?usize = null,
    style: Style = .{},
    gutter_style: Style = Style.default.withDim(),
    /// Under the last row, to tell it from the code.
    edge_style: Style = Style.default.withUnderline(),

    /// More than this are never shown.
    const limit = 8;
    const Head = struct { line: usize, text: []const u8 };

    /// The line that was clicked on, counted from zero, once.
    pub fn takeOpened(self: *StickyContext) ?usize {
        defer self.opened = null;
        return self.opened;
    }

    /// Goes up from the line, to each one that is indented less.
    fn find(self: StickyContext, storage: *[limit]Head) []Head {
        const most = @min(self.max_rows, limit);
        if (most == 0 or self.line == 0) return storage[0..0];
        var lines = std.mem.splitScalar(u8, self.content, '\n');
        for (0..self.line) |_| _ = lines.next() orelse return storage[0..0];
        const start = lines.index orelse return storage[0..0];

        var indent: usize = 0;
        // Blank lines belong to the block around them.
        while (lines.next()) |line| {
            indent = self.indentOf(line) orelse continue;
            break;
        }
        var n: usize = 0;
        var number = self.line;
        var above = std.mem.splitBackwardsScalar(u8, self.content[0..start -| 1], '\n');
        while (above.next()) |line| {
            number -|= 1;
            const at = self.indentOf(line) orelse continue;
            if (at >= indent) continue;
            indent = at;
            const trimmed = std.mem.trim(u8, line, " \t\r");
            // A lone brace or `} else {` does not say what the block is.
            if (!std.ascii.isAlphanumeric(trimmed[0]) and trimmed[0] != '@' and trimmed[0] != '_' and trimmed[0] < 0x80) {
                indent += 1;
                continue;
            }
            storage[n] = .{ .line = number, .text = line };
            n += 1;
            if (n == most or at == 0) break;
        }
        std.mem.reverse(Head, storage[0..n]);
        return storage[0..n];
    }

    fn indentOf(self: StickyContext, line: []const u8) ?usize {
        const trimmed = std.mem.trimStart(u8, line, " \t\r");
        if (trimmed.len == 0) return null;
        return syntax.lineWidth(line[0 .. line.len - trimmed.len], self.tab_width);
    }

    /// Rows it needs. Give it that many at the top of the view.
    pub fn height(self: StickyContext) u16 {
        var storage: [limit]Head = undefined;
        return @intCast(self.find(&storage).len);
    }

    /// A click on a row opens the line that it shows.
    pub fn handleMouse(self: *StickyContext, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position())) return false;
        var storage: [limit]Head = undefined;
        const heads = self.find(&storage);
        const row = event.row - area.y;
        if (row >= heads.len) return false;
        self.opened = heads[row].line;
        return true;
    }

    pub fn render(self: StickyContext, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var storage: [limit]Head = undefined;
        const heads = self.find(&storage);
        if (heads.len == 0) return;
        const total = std.mem.count(u8, std.mem.trimEnd(u8, self.content, "\n"), "\n") + 1;
        // As wide as in `CodeView`, so that the code lines up.
        const digits: u16 = @intCast(std.fmt.count("{d}", .{self.first_line +| total}));
        const gutter: u16 = if (self.line_numbers and digits + 1 < area.width) digits + 1 else 0;
        const shown = @min(heads.len, area.height);
        for (heads[heads.len - shown ..], 0..) |head, k| {
            const row = rows.rowRect(area, k);
            buf.fill(row, " ", self.style);
            if (gutter > 0) {
                var scratch: [24]u8 = undefined;
                const number = std.fmt.bufPrint(&scratch, "{d}", .{self.first_line +| head.line}) catch unreachable;
                _ = buf.setString(row.x + gutter - 1 -| @as(u16, @intCast(number.len)), row.y, number, gutter, self.gutter_style.over(self.style));
            }
            var state: u32 = 0;
            syntax.draw(buf, .init(row.x + gutter, row.y, row.width - gutter, 1), head.text, &state, .{ .language = self.language, .colors = self.colors, .style = self.style, .tab_width = self.tab_width });
            if (k + 1 == shown) buf.restyle(row, self.edge_style);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const code =
    \\fn cook() void {
    \\    for (pots) |pot| {
    \\        if (pot.hot) {
    \\            serve();
    \\        } else {
    \\            wait();
    \\
    \\            stir();
    \\        }
    \\    }
    \\}
    \\fn tea() void {}
;

test "the heads of the blocks around a line" {
    var context: StickyContext = .{ .content = code, .line = 5 };
    try testing.expectEqual(3, context.height());
    try expectRender(testing.allocator, 30, 3, context,
        \\ 1 fn cook() void {
        \\ 2     for (pots) |pot| {
        \\ 3         if (pot.hot) {
    );
    // From a blank line on.
    context.line = 6;
    try testing.expectEqual(3, context.height());
    context.max_rows = 1;
    try expectRender(testing.allocator, 30, 3, context, " 3         if (pot.hot) {");
    try testing.expect(context.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, .init(0, 0, 30, 1)));
    try testing.expectEqual(2, context.takeOpened());
    for ([_]usize{ 0, 11, 12, 99, std.math.maxInt(usize) }) |line| {
        context.line = line;
        try testing.expectEqual(0, context.height());
    }
}
