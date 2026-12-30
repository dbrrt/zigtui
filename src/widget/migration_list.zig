//! `MigrationList`: steps that change a database, which of them ran, and which
//! would run to get to the one under the cursor.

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

pub const Migration = struct {
    id: []const u8,
    name: []const u8 = "",
    state: enum { pending, applied, failed, changed } = .pending,
    /// When it ran.
    age: []const u8 = "",
    /// It cannot be undone.
    one_way: bool = false,
};

pub const MigrationList = struct {
    /// The oldest first.
    migrations: []const Migration = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The database is to end up right after this one.
    target: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    applied_style: Style = Style.default.withFg(.green),
    pending_style: Style = Style.default.withFg(.blue),
    failed_style: Style = Style.default.withFg(.red),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Direction = enum { none, up, down };

    /// What Enter asked for, once.
    pub fn takeTarget(self: *MigrationList) ?usize {
        return rows.take(&self.target);
    }

    /// What would happen to a migration on the way to the selected one.
    pub fn planned(self: MigrationList, i: usize) Direction {
        const to = @min(self.selected, self.migrations.len -| 1);
        const applied = self.migrations[i].state == .applied or self.migrations[i].state == .changed;
        if (i <= to and !applied) return .up;
        if (i > to and applied) return .down;
        return .none;
    }

    fn list(area: Rect) Rect {
        // The last line sums up.
        return .init(area.x, area.y, area.width, area.height - @intFromBool(area.height > 2));
    }

    /// Enter asks to migrate up or down to the selected one.
    pub fn handleKey(self: *MigrationList, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "target", self.migrations.len, list(area).height);
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *MigrationList, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, list(area), self.migrations.len) != .none;
    }

    pub fn render(self: MigrationList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.migrations.len == 0) return;
        buf.fill(area, " ", self.style);
        const ids = rows.widest(self.migrations, "id", area.width / 3);
        const inside = list(area);
        var it = rows.visible(self, self.migrations.len, inside);
        while (it.next()) |row| {
            const step = self.migrations[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.migrations.len - 1), buf);
            const symbol: []const u8, const st = switch (step.state) {
                .pending => .{ "○", self.pending_style },
                .applied => .{ "✓", self.applied_style },
                .failed => .{ "✗", self.failed_style },
                .changed => .{ "!", self.warning_style },
            };
            const way: []const u8, const way_style = switch (self.planned(row.index)) {
                .none => .{ "  ", self.meta_style },
                .up => .{ "▲ ", self.pending_style },
                .down => .{ "▼ ", if (step.one_way) self.failed_style else self.warning_style },
            };
            var rest = rows.left(row.rect, way, way_style.over(base), buf);
            rest = rows.skip(rows.left(rest, symbol, st.over(base), buf), 1);
            rest = rows.column(rest, step.id, ids, self.meta_style.over(base), buf);
            rest = rows.right(rest, step.age, 12, self.meta_style.over(base), buf);
            if (step.one_way) rest = rows.right(rest, "one way", 12, self.warning_style.over(base), buf);
            if (step.state == .changed) rest = rows.right(rest, "changed since", 12, self.warning_style.over(base), buf);
            rows.cut(rest, step.name, base, buf);
        }
        if (inside.height == area.height) return;
        var up: usize = 0;
        var down: usize = 0;
        for (0..self.migrations.len) |i| switch (self.planned(i)) {
            .none => {},
            .up => up += 1,
            .down => down += 1,
        };
        var foot = rows.rowRect(area, area.height - 1);
        if (up + down == 0) return rows.cut(foot, "Nothing to run", self.meta_style.over(self.style), buf);
        if (up > 0) foot = rows.skip(rows.leftFmt(foot, "▲ {d} to run", .{up}, self.pending_style.over(self.style), buf), 2);
        if (down > 0) _ = rows.leftFmt(foot, "▼ {d} to undo", .{down}, self.warning_style.over(self.style), buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "what would run on the way to the selected one" {
    var list: MigrationList = .{ .selected = 2, .migrations = &.{
        .{ .id = "001", .name = "tables", .state = .applied, .age = "1y" },
        .{ .id = "002", .name = "orders", .state = .applied, .age = "3w" },
        .{ .id = "003", .name = "wine" },
    } };
    try expectRender(testing.allocator, 26, 5, list,
        \\  ✓ 001 tables          1y
        \\  ✓ 002 orders          3w
        \\▲ ○ 003 wine
        \\
        \\▲ 1 to run
    );
    const area: Rect = .init(0, 0, 26, 5);
    _ = list.handleKey(.{ .code = .home }, area);
    try testing.expectEqual(.down, list.planned(1));
    try testing.expectEqual(.none, list.planned(2));
    _ = list.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(0, list.takeTarget());
}
