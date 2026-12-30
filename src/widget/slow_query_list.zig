//! `SlowQueryList`: kinds of queries by the time they take together, with how
//! often they run and how long one takes.

const std = @import("std");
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

pub const QueryStat = struct {
    /// The query with its values left out.
    query: []const u8,
    calls: f64 = 0,
    mean_ms: f64 = 0,

    pub fn total(self: QueryStat) f64 {
        const n = self.calls * self.mean_ms;
        return if (n > 0 and std.math.isFinite(n)) n else 0;
    }
};

pub const SlowQueryList = struct {
    queries: []const QueryStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    /// One that takes longer than this is marked.
    slow_ms: f64 = 100,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.blue),
    slow_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *SlowQueryList) ?usize {
        return rows.take(&self.picked);
    }

    fn list(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    /// Enter opens a query.
    pub fn handleKey(self: *SlowQueryList, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.queries.len, list(area).height);
    }

    /// A double click opens a query, and the wheel scrolls.
    pub fn handleMouse(self: *SlowQueryList, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", list(area), self.queries.len);
    }

    fn ms(value: f64) u64 {
        return if (value > 0) @intFromFloat(@min(value, 1e15)) else 0;
    }

    pub fn render(self: SlowQueryList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.queries.len == 0) return;
        buf.fill(area, " ", self.style);
        const inside = list(area);
        const meta = self.meta_style.over(self.style);
        if (inside.height < area.height) {
            var head = rows.number(rows.rowRect(area, 0), "share", 11, meta, buf);
            head = rows.number(head, "calls", 6, meta, buf);
            _ = rows.number(head, "each", 7, meta, buf);
        }
        var all: f64 = 0;
        for (self.queries) |query| all += query.total();
        var it = rows.visible(self, self.queries.len, inside);
        while (it.next()) |row| {
            const query = self.queries[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.queries.len - 1), buf);
            const share = if (all > 0) query.total() / all else 0;
            var a: [32]u8 = undefined;
            rows.bar(rows.first(row.rect, 6), share, self.bar_style.over(base), self.meta_style.over(base), buf);
            const percent = std.fmt.bufPrint(&a, "{d:.0}%", .{@min(share, 1) * 100}) catch "";
            var rest = rows.number(rows.skip(row.rect, 7), percent, 4, base, buf);
            rest = rows.number(rest, format.compact(query.calls, &a), 6, base, buf);
            rest = rows.number(rest, format.duration(ms(query.mean_ms), &a), 7, if (query.mean_ms > self.slow_ms) self.slow_style.over(base) else base, buf);
            rows.cut(rest, query.query, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the share of the time" {
    const list: SlowQueryList = .{ .queries = &.{
        .{ .query = "select menu", .calls = 3000, .mean_ms = 1 },
        .{ .query = "report", .calls = 2, .mean_ms = 500 },
    } };
    try expectRender(testing.allocator, 38, 3, list,
        \\      share  calls    each
        \\━━━━━─  75%     3k     1ms select menu
        \\━━────  25%      2   500ms report
    );
}
