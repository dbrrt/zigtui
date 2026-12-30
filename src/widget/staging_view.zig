//! `StagingView`: the files that go into the next commit and those that do
//! not, moved between the two by a key.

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

pub const ChangedFile = struct {
    path: []const u8,
    kind: Kind = .modified,
    added: u32 = 0,
    removed: u32 = 0,

    pub const Kind = enum {
        modified,
        added,
        deleted,
        renamed,
        untracked,
        conflicted,

        fn letter(self: Kind) []const u8 {
            return switch (self) {
                .modified => "M",
                .added => "A",
                .deleted => "D",
                .renamed => "R",
                .untracked => "?",
                .conflicted => "!",
            };
        }
    };
};

/// What to do, with an index into `staged` or `changes`. Null is all of them.
pub const StagingRequest = union(enum) {
    stage: ?usize,
    unstage: ?usize,
    open_staged: usize,
    open_change: usize,
};

pub const StagingView = struct {
    staged: []const ChangedFile = &.{},
    changes: []const ChangedFile = &.{},
    /// Whether the two groups are folded, in memory of the caller. Without it
    /// they do not fold.
    folded: []bool = &.{},
    /// Counted in rows, with the two headings.
    selected: usize = 0,
    offset: usize = 0,
    request: ?StagingRequest = null,
    focused: bool = true,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    path_style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    kind_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    const Group = struct { title: []const u8, items: []const ChangedFile };

    /// What was asked for, once. The caller changes the lists.
    pub fn takeRequest(self: *StagingView) ?StagingRequest {
        defer self.request = null;
        return self.request;
    }

    fn groups(self: StagingView) [2]Group {
        return .{ .{ .title = "Staged", .items = self.staged }, .{ .title = "Changes", .items = self.changes } };
    }

    /// Space moves a file to the other group, or all of them on a heading.
    /// Enter opens a file, and Left and Right fold.
    pub fn handleKey(self: *StagingView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const all = self.groups();
        const total = rows.groupedTotal(&all, self.folded);
        const row = @min(self.selected, total - 1);
        const place = rows.placeAt(&all, self.folded, row) orelse return false;
        if (key.matches(' ', .{})) {
            if (all[place.group].items.len == 0) return false;
            self.request = if (place.group == 0) .{ .unstage = place.item } else .{ .stage = place.item };
            return true;
        }
        if (key.is(.enter)) {
            const item = place.item orelse return rows.fold(self, &all, self.folded, row, null, area.height);
            self.request = if (place.group == 0) .{ .open_staged = item } else .{ .open_change = item };
            return true;
        }
        if (key.is(.left) or key.is(.right)) return rows.fold(self, &all, self.folded, row, key.is(.left), area.height);
        return rows.handleKey(self, key, total, area.height);
    }

    /// A click selects, or folds on a heading, and the wheel scrolls. A
    /// double click moves the file to the other group.
    pub fn handleMouse(self: *StagingView, event: MouseEvent, area: Rect) bool {
        const all = self.groups();
        switch (rows.handleMouse(self, event, area, rows.groupedTotal(&all, self.folded))) {
            .none => return false,
            .scrolled => {},
            .row => |row| {
                const place = rows.placeAt(&all, self.folded, row).?;
                if (place.item == null) {
                    _ = rows.fold(self, &all, self.folded, row, null, area.height);
                } else if (event.clicks == 2) {
                    self.request = if (place.group == 0) .{ .unstage = place.item } else .{ .stage = place.item };
                }
            },
        }
        return true;
    }

    pub fn render(self: StagingView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const all = self.groups();
        const total = rows.groupedTotal(&all, self.folded);
        var it = rows.visible(self, total, area);
        while (it.next()) |row| {
            const place = rows.placeAt(&all, self.folded, row.index).?;
            const base = rows.start(self, row.rect, row.index == @min(self.selected, total - 1), buf);
            const group = all[place.group];
            const item = place.item orelse {
                const sign = if (rows.isFolded(self.folded, place.group)) "▸ " else "▾ ";
                const rest = rows.left(row.rect, sign, base, buf);
                _ = rows.leftFmt(rest, "{s} {d}", .{ group.title, group.items.len }, self.heading_style.over(base), buf);
                continue;
            };
            const file = group.items[item];
            const kind_style = switch (file.kind) {
                .added => self.added_style,
                .deleted, .conflicted => self.removed_style,
                else => self.kind_style,
            };
            var rest = rows.left(rows.skip(row.rect, 2), file.kind.letter(), kind_style.over(base), buf);
            rest = rows.skip(rest, 1);
            if (file.removed > 0) rest = rows.rightFmt(rest, 12, "-{d}", .{file.removed}, self.removed_style.over(base), buf);
            if (file.added > 0) rest = rows.rightFmt(rest, 12, "+{d}", .{file.added}, self.added_style.over(base), buf);
            rows.cut(rest, file.path, self.path_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "Space moves a file, and all of them on a heading" {
    var folded = [_]bool{ false, false };
    var view: StagingView = .{
        .staged = &.{.{ .path = "menu.zig", .added = 3 }},
        .changes = &.{ .{ .path = "a.zig", .removed = 12 }, .{ .path = "b.zig", .kind = .untracked } },
        .folded = &folded,
        .selected = 1,
    };
    const area: Rect = .init(0, 0, 24, 5);
    try expectRender(testing.allocator, 24, 5, view,
        \\▾ Staged 1
        \\  M menu.zig          +3
        \\▾ Changes 2
        \\  M a.zig            -12
        \\  ? b.zig
    );
    _ = view.handleKey(.{ .code = .{ .char = ' ' } }, area);
    try testing.expectEqual(StagingRequest{ .unstage = 0 }, view.takeRequest().?);
    _ = view.handleKey(.{ .code = .down }, area);
    _ = view.handleKey(.{ .code = .{ .char = ' ' } }, area);
    try testing.expectEqual(StagingRequest{ .stage = null }, view.takeRequest().?);
    try testing.expect(view.handleKey(.{ .code = .left }, area));
    try testing.expect(folded[1]);
    try testing.expectEqual(null, view.takeRequest());
}
