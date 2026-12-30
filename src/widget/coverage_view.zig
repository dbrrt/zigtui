//! `CoverageView`: code with how often each line ran, and what never ran
//! marked.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const syntax = @import("../syntax.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CoverageView = struct {
    content: []const u8 = "",
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    /// For each line how often it ran. Null is a line without code.
    hits: []const ?u64 = &.{},
    selected: usize = 0,
    offset: usize = 0,
    show_summary: bool = true,
    focused: bool = true,
    style: Style = .{},
    covered_style: Style = Style.default.withFg(.green),
    missed_style: Style = Style.default.withFg(.red),
    gutter_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Count = struct { covered: usize = 0, lines: usize = 0 };

    pub fn count(self: CoverageView) Count {
        var c: Count = .{};
        for (self.hits) |hit| {
            c.lines += @intFromBool(hit != null);
            c.covered += @intFromBool((hit orelse 0) > 0);
        }
        return c;
    }

    fn total(self: CoverageView) usize {
        const body = std.mem.trimEnd(u8, self.content, "\n");
        return if (body.len == 0) 0 else std.mem.count(u8, body, "\n") + 1;
    }

    fn missed(self: CoverageView, line: usize) bool {
        return line < self.hits.len and self.hits[line] != null and self.hits[line].? == 0;
    }

    fn codeArea(self: CoverageView, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_summary and area.height > 1));
    }

    /// The arrow and paging keys move, and `n` and `N` go to the next and the
    /// previous part that never ran.
    pub fn handleKey(self: *CoverageView, key: Key, area: Rect) bool {
        const n = self.total();
        if (!self.focused or n == 0) return false;
        const height = self.codeArea(area).height;
        const forward = key.matches('n', .{});
        if (!forward and !key.matches('N', .{})) return rows.handleKey(self, key, n, height);
        var at = @min(self.selected, n - 1);
        for (0..n) |_| {
            at = if (forward) (at + 1) % n else (at + n - 1) % n;
            if (!self.missed(at) or (at > 0 and self.missed(at - 1))) continue;
            self.selected = at;
            self.offset = rows.viewport(self, n, height).reveal(at);
            return true;
        }
        return false;
    }

    /// A click selects a line and the wheel scrolls.
    pub fn handleMouse(self: *CoverageView, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, self.codeArea(area), self.total()) != .none;
    }

    pub fn render(self: CoverageView, area: Rect, buf: *Buffer) void {
        const n = self.total();
        if (area.isEmpty() or n == 0) return;
        buf.fill(area, " ", self.style);
        const inside = self.codeArea(area);
        if (inside.height < area.height) {
            const c = self.count();
            const part = if (c.lines == 0) 1 else @as(f64, @floatFromInt(c.covered)) / @as(f64, @floatFromInt(c.lines));
            const rest = rows.rightFmt(rows.rowRect(area, 0), 4, "{d:.0}% of {d} lines", .{ @floor(part * 100), c.lines }, self.style, buf);
            rows.bar(rest, part, self.covered_style.over(self.style), self.missed_style.over(self.style), buf);
        }
        var it = rows.visible(self, n, inside);
        var lines = std.mem.splitScalar(u8, self.content, '\n');
        for (0..it.index) |_| _ = lines.next();
        var state = if (it.index > 0) syntax.stateAfter(self.language, self.content[0..(lines.index orelse self.content.len) -| 1]) else 0;
        while (it.next()) |row| {
            const line = lines.next() orelse break;
            const base = rows.start(self, row.rect, row.index == @min(self.selected, n - 1), buf);
            const hit = if (row.index < self.hits.len) self.hits[row.index] else null;
            var scratch: [32]u8 = undefined;
            const label = if (hit) |h| (if (h == 0) "never" else format.compact(@floatFromInt(h), &scratch)) else "";
            const st = if (self.missed(row.index)) self.missed_style else self.gutter_style;
            var rest = rows.number(row.rect, label, 5, st.over(base), buf);
            rest = rows.left(rest, if (hit == null) "  " else if (hit.? == 0) "┃ " else "│ ", if (hit == null or hit.? == 0) st.over(base) else self.covered_style.over(base), buf);
            syntax.draw(buf, rest, line, &state, .{ .language = self.language, .colors = self.colors, .style = base });
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lines that never ran are found" {
    var view: CoverageView = .{ .content = "fn a\nboil\nburn\nburn\n}", .hits = &.{ 1200, 3, 0, 0, null } };
    const area: Rect = .init(0, 0, 30, 6);
    _ = view.handleKey(.{ .code = .{ .char = 'n' } }, area);
    try testing.expectEqual(2, view.selected);
    try expectRender(testing.allocator, 30, 6, view,
        \\━━━━━━━━─────── 50% of 4 lines
        \\ 1.2k │ fn a
        \\    3 │ boil
        \\never ┃ burn
        \\never ┃ burn
        \\        }
    );
    _ = view.handleKey(.{ .code = .{ .char = 'n' } }, area);
    try testing.expectEqual(2, view.selected);
}
