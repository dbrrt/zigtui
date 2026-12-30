//! `QueryHistory`: queries that ran before, on one line each, to find one and
//! run it again.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PastQuery = struct {
    /// Line breaks and indentation are drawn as one space.
    sql: []const u8,
    ms: u64 = 0,
    /// Rows it returned or changed.
    rows: ?u64 = null,
    failed: bool = false,
    age: []const u8 = "",
};

pub const QueryHistory = struct {
    queries: []const PastQuery = &.{},
    /// Only queries that contain this, in any case.
    filter: []const u8 = "",
    selected: usize = 0,
    offset: usize = 0,
    /// The index in `queries` of the one to run again.
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    match_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *QueryHistory) ?usize {
        return rows.take(&self.picked);
    }

    fn found(self: QueryHistory, i: usize) bool {
        return self.filter.len == 0 or std.ascii.indexOfIgnoreCase(self.queries[i].sql, self.filter) != null;
    }

    /// How many queries the filter leaves.
    pub fn count(self: QueryHistory) usize {
        var n: usize = 0;
        for (0..self.queries.len) |i| n += @intFromBool(self.found(i));
        return n;
    }

    fn at(self: QueryHistory, row: usize) ?usize {
        var left = row;
        for (0..self.queries.len) |i| {
            if (!self.found(i)) continue;
            if (left == 0) return i;
            left -= 1;
        }
        return null;
    }

    /// Enter picks a query.
    pub fn handleKey(self: *QueryHistory, key: Key, area: Rect) bool {
        const n = self.count();
        if (!self.focused or n == 0) return false;
        if (!key.is(.enter)) return rows.handleKey(self, key, n, area.height);
        self.picked = self.at(@min(self.selected, n - 1));
        return true;
    }

    /// A double click picks a query, and the wheel scrolls.
    pub fn handleMouse(self: *QueryHistory, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.count());
        if (hit == .row and event.clicks == 2) self.picked = self.at(hit.row);
        return hit != .none;
    }

    pub fn render(self: QueryHistory, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const n = self.count();
        if (n == 0) return rows.cut(rows.rowRect(area, 0), if (self.queries.len == 0) "No queries yet" else "No query matches", self.meta_style.over(self.style), buf);
        var it = rows.visible(self, n, area);
        while (it.next()) |row| {
            const query = self.queries[self.at(row.index).?];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, n - 1), buf);
            const meta = self.meta_style.over(base);
            var a: [32]u8 = undefined;
            var rest = rows.left(row.rect, if (query.failed) "✗ " else "✓ ", (if (query.failed) self.failed_style else self.ok_style).over(base), buf);
            rest = rows.right(rest, query.age, 20, meta, buf);
            rest = rows.right(rest, format.duration(query.ms, &a), 20, meta, buf);
            if (query.rows) |found_rows| rest = rows.rightFmt(rest, 24, "{s} rows", .{format.compact(@floatFromInt(found_rows), &a)}, meta, buf);
            self.drawSql(rest, query.sql, base, buf);
        }
    }

    fn drawSql(self: QueryHistory, row: Rect, sql: []const u8, base: Style, buf: *Buffer) void {
        const spot = if (self.filter.len > 0) std.ascii.indexOfIgnoreCase(sql, self.filter) else null;
        const hit = spot orelse sql.len;
        var rest = row;
        var i: usize = 0;
        var gap = false;
        while (i < sql.len) {
            const next = text.nextBoundary(sql, i);
            defer i = next;
            if (std.ascii.isWhitespace(sql[i])) {
                gap = i > 0;
                continue;
            }
            const wide = text.width(sql[i..next]);
            if (rest.width <= wide + @intFromBool(gap) and std.mem.trim(u8, sql[next..], " \n\t\r").len > 0) return rows.cut(rest, "…", base, buf);
            if (gap) rest = rows.skip(rest, 1);
            gap = false;
            rest = rows.left(rest, sql[i..next], if (i >= hit and i < hit + self.filter.len) self.match_style.over(base) else base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "one line for each query, and the filter" {
    var history: QueryHistory = .{ .queries = &.{
        .{ .sql = "select *\n  from orders", .ms = 12, .rows = 1200, .age = "2m" },
        .{ .sql = "drop table soup", .failed = true, .age = "1h" },
        .{ .sql = "select a_long_name from tables", .ms = 4, .age = "3h" },
    } };
    try expectRender(testing.allocator, 32, 3, history,
        \\✓ select * from orders   12ms 2m
        \\✗ drop table soup         0ms 1h
        \\✓ select a_long_name fro… 4ms 3h
    );
    history.filter = "SELECT";
    try testing.expectEqual(2, history.count());
    _ = history.handleKey(.{ .code = .end }, .init(0, 0, 32, 3));
    _ = history.handleKey(.{ .code = .enter }, .init(0, 0, 32, 3));
    try testing.expectEqual(2, history.takePicked());
}
