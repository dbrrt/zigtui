//! `TagList`: release tags with their commit, signature check, age, and keys
//! to create, push, or delete them.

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

pub const GitTag = struct {
    name: []const u8,
    commit: []const u8 = "",
    message: []const u8 = "",
    signature: enum { unsigned, verified, bad } = .unsigned,
    pushed: bool = true,
    age_ms: u64 = 0,
};

pub const TagList = struct {
    tags: []const GitTag = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No tags",
    focused: bool = true,
    style: Style = .{},
    tag_style: Style = Style.default.withFg(.yellow).withBold(),
    verified_style: Style = Style.default.withFg(.green),
    danger_style: Style = Style.default.withFg(.red),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { checkout: usize, create, push: usize, delete: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *TagList) ?Request {
        return rows.take(&self.request);
    }

    /// `n` creates a tag, Enter checks one out, `p` pushes it, and `x` or
    /// Delete removes it.
    pub fn handleKey(self: *TagList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.request = .create;
            return true;
        }
        const n = self.tags.len;
        if (n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .checkout = at };
        } else if (key.matches('p', .{})) {
            self.request = .{ .push = at };
        } else if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .delete = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click checks out the tag, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *TagList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.tags.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .checkout = hit.row };
        return hit != .none;
    }

    pub fn render(self: TagList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.tags.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const names = rows.widest(self.tags, "name", area.width / 3);
        const commits = rows.widest(self.tags, "commit", 10);
        var it = rows.visible(self, self.tags.len, area);
        while (it.next()) |row| {
            const tag = self.tags[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.tags.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const mark_st = switch (tag.signature) {
                .verified => .{ "✓ ", self.verified_style.over(base) },
                .bad => .{ "✗ ", self.danger_style.over(base) },
                .unsigned => .{ "· ", meta },
            };
            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.column(rest, tag.name, names, self.tag_style.over(base), buf);
            if (commits > 0) rest = rows.column(rest, tag.commit, commits, meta, buf);
            if (tag.age_ms > 0) {
                var age_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(tag.age_ms, &age_buf), 8, meta, buf);
            }
            if (!tag.pushed) rest = rows.right(rest, "↑local", 6, self.accent_style.over(base), buf);
            rows.cut(rest, tag.message, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "tags, signature marks and push state" {
    var list: TagList = .{ .tags = &.{
        .{ .name = "v2.5.0", .commit = "8a41c2f", .message = "winter menu", .signature = .verified, .pushed = false },
        .{ .name = "v2.4.1", .commit = "3b19e04", .message = "fix tax rounding", .age_ms = 172_800_000 },
    } };
    try expectRender(testing.allocator, 48, 2, list,
        \\✓ v2.5.0 8a41c2f winter menu              ↑local
        \\· v2.4.1 3b19e04 fix tax rounding         2d 00h
    );
    const area: Rect = .init(0, 0, 48, 2);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'p' } }, area));
    try testing.expectEqual(TagList.Request{ .push = 0 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'n' } }, area));
    try testing.expectEqual(TagList.Request.create, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, TagList{}, "N");
}
