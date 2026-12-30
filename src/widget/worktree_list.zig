//! `WorktreeList`: linked working trees of a repository, with which branch
//! each has checked out and whether it has unfinished changes.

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

pub const Worktree = struct {
    path: []const u8,
    branch: []const u8 = "",
    /// Commit shown when detached.
    head: []const u8 = "",
    is_current: bool = false,
    is_dirty: bool = false,
    is_locked: bool = false,
};

pub const WorktreeList = struct {
    worktrees: []const Worktree = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withFg(.green).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, add, toggle_lock: usize, remove: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *WorktreeList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter opens a worktree, `n` asks to add one, `l` locks or unlocks, and
    /// `x` or Delete asks to remove it.
    pub fn handleKey(self: *WorktreeList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.request = .add;
            return true;
        }
        const n = self.worktrees.len;
        if (n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('l', .{})) {
            self.request = .{ .toggle_lock = at };
        } else if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .remove = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *WorktreeList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.worktrees.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    fn labelOf(wt: Worktree) []const u8 {
        if (wt.branch.len > 0) return wt.branch;
        if (wt.head.len > 0) return wt.head;
        return "(detached)";
    }

    pub fn render(self: WorktreeList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.worktrees.len == 0) return;
        buf.fill(area, " ", self.style);
        var names: u16 = 0;
        for (self.worktrees) |wt| names = @max(names, @import("../text.zig").width(labelOf(wt)));
        names = @min(names, area.width / 3);
        var it = rows.visible(self, self.worktrees.len, area);
        while (it.next()) |row| {
            const wt = self.worktrees[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.worktrees.len - 1), buf);
            const meta = self.meta_style.over(base);
            const warn = self.warning_style.over(base);
            var rest = rows.left(row.rect, if (wt.is_current) "● " else "○ ", if (wt.is_current) self.active_style.over(base) else meta, buf);
            rest = rows.column(rest, labelOf(wt), names, if (wt.is_current) self.active_style.over(base) else base, buf);
            if (wt.is_locked) rest = rows.right(rest, "locked", 8, warn, buf);
            if (wt.is_dirty) rest = rows.right(rest, "* dirty", 8, warn, buf);
            rows.cut(rest, wt.path, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "current, dirty and locked worktrees" {
    var list: WorktreeList = .{ .worktrees = &.{
        .{ .branch = "main", .path = "~/kitchen", .is_current = true },
        .{ .branch = "winter", .path = "~/kitchen-winter", .is_dirty = true, .is_locked = true },
        .{ .head = "9c4a12f", .path = "~/kitchen- tasting" },
    } };
    try expectRender(testing.allocator, 46, 3, list,
        \\● main    ~/kitchen
        \\○ winter  ~/kitchen-winter      * dirty locked
        \\○ 9c4a12f ~/kitchen- tasting
    );
    const area: Rect = .init(0, 0, 46, 3);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'l' } }, area));
    try testing.expectEqual(WorktreeList.Request{ .toggle_lock = 0 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'n' } }, area));
    try testing.expectEqual(WorktreeList.Request.add, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, list, "●");
}
