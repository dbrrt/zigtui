//! `SubmoduleList`: Git submodules with their pinned commit, tracked branch,
//! working-tree sync state, and keys to initialize or update them.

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

pub const Submodule = struct {
    path: []const u8,
    branch: []const u8 = "",
    hash: []const u8 = "",
    state: enum { synced, ahead, behind, dirty, uninitialized } = .synced,
};

pub const SubmoduleList = struct {
    submodules: []const Submodule = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No submodules",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    ahead_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    hash_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, update: usize, init: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *SubmoduleList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter opens a submodule, `u` updates it, and `i` initializes an
    /// uninitialized one.
    pub fn handleKey(self: *SubmoduleList, key: Key, area: Rect) bool {
        const n = self.submodules.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('u', .{})) {
            self.request = .{ .update = at };
        } else if (key.matches('i', .{})) {
            if (self.submodules[at].state != .uninitialized) return false;
            self.request = .{ .init = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *SubmoduleList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.submodules.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    pub fn render(self: SubmoduleList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.submodules.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const paths = rows.widest(self.submodules, "path", area.width / 2);
        var it = rows.visible(self, self.submodules.len, area);
        while (it.next()) |row| {
            const sub = self.submodules[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.submodules.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const mark_st = switch (sub.state) {
                .synced => .{ "● ", self.ok_style.over(base) },
                .ahead => .{ "↑ ", self.ahead_style.over(base) },
                .behind => .{ "↓ ", self.warning_style.over(base) },
                .dirty => .{ "! ", self.danger_style.over(base) },
                .uninitialized => .{ "○ ", meta },
            };
            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.column(rest, sub.path, paths, if (sub.state == .uninitialized) meta else base, buf);
            if (sub.hash.len > 0) {
                rest = rows.right(rest, sub.hash[0..@min(sub.hash.len, 8)], 6, self.hash_style.over(base), buf);
            }
            switch (sub.state) {
                .dirty => rest = rows.right(rest, "dirty", 6, self.danger_style.over(base), buf),
                .ahead => rest = rows.right(rest, "ahead", 6, self.ahead_style.over(base), buf),
                .behind => rest = rows.right(rest, "behind", 6, self.warning_style.over(base), buf),
                .uninitialized => rest = rows.right(rest, "uninit", 6, meta, buf),
                .synced => {},
            }
            rows.cut(rest, sub.branch, self.ahead_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "submodule states, hashes and update requests" {
    var list: SubmoduleList = .{ .submodules = &.{
        .{ .path = "vendor/tree-sitter", .branch = "v0.22", .hash = "8f3a1c2", .state = .synced },
        .{ .path = "themes/kanagawa", .branch = "main", .hash = "41d9e0b", .state = .dirty },
        .{ .path = "grammars/zig", .state = .uninitialized },
    } };
    try expectRender(testing.allocator, 46, 3, list,
        \\● vendor/tree-sitter v0.22             8f3a1c2
        \\! themes/kanagawa    main        dirty 41d9e0b
        \\○ grammars/zig                          uninit
    );
    const area: Rect = .init(0, 0, 46, 3);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'u' } }, area));
    try testing.expectEqual(SubmoduleList.Request{ .update = 0 }, list.takeRequest().?);
    try testing.expect(!list.handleKey(.{ .code = .{ .char = 'i' } }, area));
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, SubmoduleList{}, "N");
}
