//! `LogPatterns`: lines of a log that differ only in some places, counted
//! together.

const std = @import("std");
const Level = @import("badge.zig").Level;
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const LogPattern = struct {
    /// `<*>` stands for what differs.
    text: []const u8,
    count: u64 = 0,
    level: Level = .neutral,
    /// How many there were over time, the latest last.
    history: []const u64 = &.{},
    /// It was not there before.
    is_new: bool = false,
};

pub const LogPatterns = struct {
    patterns: []const LogPattern = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    /// Columns for the history.
    history_width: u16 = 10,
    focused: bool = true,
    style: Style = .{},
    hole_style: Style = Style.default.withFg(.cyan),
    history_style: Style = Style.default.withFg(.blue),
    new_style: Style = Style.default.withFg(.magenta).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The pattern whose lines to show, once.
    pub fn takeOpened(self: *LogPatterns) ?usize {
        return rows.take(&self.opened);
    }

    /// The arrow and paging keys move, and Enter opens a pattern.
    pub fn handleKey(self: *LogPatterns, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "opened", self.patterns.len, area.height);
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *LogPatterns, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "opened", area, self.patterns.len);
    }

    pub fn render(self: LogPatterns, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.patterns.len == 0) return;
        buf.fill(area, " ", self.style);
        var it = rows.visible(self, self.patterns.len, area);
        while (it.next()) |row| {
            const pattern = self.patterns[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.patterns.len - 1), buf);
            var scratch: [32]u8 = undefined;
            const level = Style.default.withFg(pattern.level.color()).over(base);
            var rest = rows.number(row.rect, format.compact(@floatFromInt(pattern.count), &scratch), 5, level, buf);
            if (area.width >= self.history_width *| 3 and self.history_width > 0) {
                self.renderHistory(pattern.history, rows.first(rest, self.history_width), base, buf);
                rest = rows.skip(rest, self.history_width +| 1);
            }
            rest = rows.left(rest, pattern.level.symbol(), level, buf);
            rest = rows.skip(rest, 1);
            if (pattern.is_new) rest = rows.left(rest, "new ", self.new_style.over(base), buf);
            var parts = std.mem.splitSequence(u8, pattern.text, "<*>");
            while (parts.next()) |part| {
                if (part.len > 0) rest = rows.left(rest, part, base, buf);
                if (parts.index != null) rest = rows.left(rest, "<*>", self.hole_style.over(base), buf);
            }
        }
    }

    /// Each has its own scale, since a rare one can matter more.
    fn renderHistory(self: LogPatterns, history: []const u64, row: Rect, base: Style, buf: *Buffer) void {
        const shown = history[history.len -| row.width..];
        var most: u64 = 0;
        for (shown) |n| most = @max(most, n);
        for (shown, 0..) |n, i| {
            const cell = rows.first(rows.skip(row, row.width - shown.len + i), 1);
            bars.draw(buf, cell, .up, 0, if (n == 0) 0 else @max(1, bars.scale(n, most, 8)), self.history_style.over(base));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "what differs stands out" {
    var patterns: LogPatterns = .{ .history_width = 4, .patterns = &.{
        .{ .text = "table <*> waits <*> s", .count = 12_400, .level = .warning, .history = &.{ 0, 1, 4, 8 } },
        .{ .text = "out of soup", .count = 3, .level = .danger, .is_new = true },
    } };
    try expectRender(testing.allocator, 36, 2, patterns,
        \\  12k  ▁▄█ ! table <*> waits <*> s
        \\    3      ✗ new out of soup
    );
    _ = patterns.handleKey(.{ .code = .enter }, .init(0, 0, 36, 2));
    try testing.expectEqual(0, patterns.takeOpened());
}
