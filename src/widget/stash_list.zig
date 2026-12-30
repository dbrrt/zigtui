//! `StashList`: saved changes set aside from a working tree, with the branch
//! they came from and how many files they touch.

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

pub const StashEntry = struct {
    /// Such as `stash@{0}`.
    name: []const u8,
    branch: []const u8 = "",
    message: []const u8 = "",
    files: u32 = 0,
    age_ms: u64 = 0,
};

pub const StashList = struct {
    stashes: []const StashEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No stashes",
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, apply: usize, pop: usize, drop: usize };

    /// What the user asked to do with a stash, once.
    pub fn takeRequest(self: *StashList) ?Request {
        return rows.take(&self.request);
    }

    /// Space inspects, Enter applies, `p` pops, and `x` or Delete drops.
    pub fn handleKey(self: *StashList, key: Key, area: Rect) bool {
        const n = self.stashes.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.matches(' ', .{})) {
            self.request = .{ .inspect = at };
        } else if (key.is(.enter)) {
            self.request = .{ .apply = at };
        } else if (key.matches('p', .{})) {
            self.request = .{ .pop = at };
        } else if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .drop = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click applies, and the wheel scrolls.
    pub fn handleMouse(self: *StashList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.stashes.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .apply = hit.row };
        return hit != .none;
    }

    pub fn render(self: StashList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.stashes.len == 0) return rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
        const names = rows.widest(self.stashes, "name", area.width / 3);
        const branches = rows.widest(self.stashes, "branch", area.width / 4);
        var it = rows.visible(self, self.stashes.len, area);
        while (it.next()) |row| {
            const stash = self.stashes[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.stashes.len - 1), buf);
            const meta = self.meta_style.over(base);
            var rest = rows.column(row.rect, stash.name, names, self.key_style.over(base), buf);
            if (branches > 0) rest = rows.column(rest, stash.branch, branches, meta, buf);
            if (stash.age_ms > 0) {
                var age_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(stash.age_ms, &age_buf), 8, meta, buf);
            }
            if (stash.files > 0) rest = rows.rightFmt(rest, 8, "{d}f", .{stash.files}, meta, buf);
            rows.cut(rest, stash.message, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stashes, keys and wide text" {
    var list: StashList = .{ .stashes = &.{
        .{ .name = "stash@{0}", .branch = "main", .message = "halfway through ramen", .files = 3, .age_ms = 120_000 },
        .{ .name = "stash@{1}", .branch = "menu", .message = "味噌のメモ", .files = 1 },
    } };
    try expectRender(testing.allocator, 48, 2, list,
        \\stash@{0} main halfway through ramen   3f 2m 00s
        \\stash@{1} menu 味噌のメモ                     1f
    );
    const area: Rect = .init(0, 0, 48, 2);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'p' } }, area));
    try testing.expectEqual(StashList.Request{ .pop = 0 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .delete }, area));
    try testing.expectEqual(StashList.Request{ .drop = 1 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, StashList{}, "N");
}
