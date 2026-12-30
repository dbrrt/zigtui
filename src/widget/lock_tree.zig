//! `LockTree`: sessions of a database that wait for each other, below the one
//! that holds them up. A circle of them is a deadlock.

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

pub const LockSession = struct {
    id: []const u8,
    /// What it runs, or that it is idle.
    query: []const u8 = "",
    /// The table or row it holds or waits for.
    object: []const u8 = "",
    ms: u64 = 0,
    /// The index of the session it waits for.
    waits_for: ?usize = null,
};

pub const LockTree = struct {
    sessions: []const LockSession = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The index in `sessions` of the one to end.
    kill: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    holder_style: Style = Style.default.withFg(.red),
    waiting_style: Style = Style.default.withFg(.yellow),
    object_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeKill(self: *LockTree) ?usize {
        return rows.take(&self.kill);
    }

    fn parent(self: LockTree, i: usize) ?usize {
        const p = self.sessions[i].waits_for orelse return null;
        return if (p < self.sessions.len and p != i) p else null;
    }

    /// Steps to a session that waits for nobody, or null in a circle.
    fn depth(self: LockTree, i: usize) ?usize {
        var at = i;
        for (0..self.sessions.len) |n| at = self.parent(at) orelse return n;
        return null;
    }

    fn childAfter(self: LockTree, of: ?usize, from: usize) ?usize {
        for (from..self.sessions.len) |i| {
            if (std.meta.eql(self.parent(i), of)) return i;
        }
        return null;
    }

    /// The next one down the tree.
    fn next(self: LockTree, i: usize) ?usize {
        if (self.childAfter(i, 0)) |child| return child;
        var at = i;
        while (true) {
            const up = self.parent(at);
            if (self.childAfter(up, at + 1)) |sibling| return sibling;
            at = up orelse return null;
        }
    }

    /// The session in a row: the trees first, then those in or behind a circle.
    pub fn sessionAt(self: LockTree, row: usize) ?usize {
        var left = row;
        var at = self.childAfter(null, 0);
        while (at) |i| : (at = self.next(i)) {
            if (left == 0) return i;
            left -= 1;
        }
        for (0..self.sessions.len) |i| {
            if (self.depth(i) != null) continue;
            if (left == 0) return i;
            left -= 1;
        }
        return null;
    }

    /// `x` asks to end the selected session.
    pub fn handleKey(self: *LockTree, key: Key, area: Rect) bool {
        const n = self.sessions.len;
        if (!self.focused or n == 0) return false;
        if (!key.matches('x', .{})) return rows.handleKey(self, key, n, area.height);
        self.kill = self.sessionAt(@min(self.selected, n - 1));
        return true;
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *LockTree, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.sessions.len) != .none;
    }

    pub fn render(self: LockTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.sessions.len == 0) return;
        buf.fill(area, " ", self.style);
        var it = rows.visible(self, self.sessions.len, area);
        while (it.next()) |row| {
            const i = self.sessionAt(row.index) orelse return;
            const session = self.sessions[i];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.sessions.len - 1), buf);
            const meta = self.meta_style.over(base);
            var rest = row.rect;
            const level = self.depth(i);
            if (level) |n| {
                rest = rows.skip(rest, (n -| 1) *| 2);
                if (n > 0) rest = rows.left(rest, "╰ ", meta, buf);
            } else rest = rows.left(rest, "✗ ", self.holder_style.over(base), buf);
            const holds = level == 0 and self.childAfter(i, 0) != null;
            const st = if (level == null or holds) self.holder_style else if (level == 0) base else self.waiting_style;
            rest = rows.skip(rows.left(rest, session.id, st.over(base).withBold(), buf), 1);
            var a: [32]u8 = undefined;
            rest = rows.right(rest, format.duration(session.ms, &a), 10, base, buf);
            const word: []const u8 = if (level == null) "deadlock" else if (holds) "holds" else if (level == 0) "" else "waits for";
            if (rest.width > 30) {
                const what = rows.widest(self.sessions, "object", 14);
                _ = rows.left(rows.skip(rest, rest.width - what), session.object, self.object_style.over(base), buf);
                rest = rows.first(rest, rest.width - what -| 1);
                rest = rows.right(rest, word, 10, st.over(base), buf);
            }
            rows.cut(rest, session.query, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a tree of sessions, and a circle" {
    var tree: LockTree = .{ .sessions = &.{
        .{ .id = "11", .query = "update", .object = "menu", .waits_for = 2, .ms = 4000 },
        .{ .id = "12", .query = "select", .waits_for = 0, .ms = 2000 },
        .{ .id = "13", .query = "idle", .object = "menu", .ms = 9000 },
        .{ .id = "14", .query = "delete", .waits_for = 4 },
        .{ .id = "15", .query = "delete", .waits_for = 3 },
    } };
    try expectRender(testing.allocator, 42, 5, tree,
        \\13 idle                      holds menu 9s
        \\╰ 11 update              waits for menu 4s
        \\  ╰ 12 select            waits for      2s
        \\✗ 14 delete              deadlock      0ms
        \\✗ 15 delete              deadlock      0ms
    );
    _ = tree.handleKey(.{ .code = .{ .char = 'x' } }, .init(0, 0, 42, 5));
    try testing.expectEqual(2, tree.takeKill());
}
