//! `PackageUpdates`: newer versions of what is installed, how big the step
//! is, and which of them to take.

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

pub const PackageUpdate = struct {
    name: []const u8,
    installed: []const u8 = "",
    available: []const u8 = "",
    kind: enum { patch, minor, major } = .patch,
    /// It closes a hole.
    is_security: bool = false,
    bytes: u64 = 0,
    note: []const u8 = "",
};

pub const PackageUpdates = struct {
    updates: []const PackageUpdate = &.{},
    /// Which ones to take. Space turns them on and off.
    checked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Enter asked to install what is checked.
    confirmed: bool = false,
    focused: bool = true,
    style: Style = .{},
    patch_style: Style = Style.default.withFg(.green),
    minor_style: Style = Style.default.withFg(.blue),
    major_style: Style = Style.default.withFg(.yellow),
    security_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeConfirmed(self: *PackageUpdates) bool {
        defer self.confirmed = false;
        return self.confirmed;
    }

    fn list(area: Rect) Rect {
        return .init(area.x, area.y, area.width, area.height - @intFromBool(area.height > 2));
    }

    fn isChecked(self: PackageUpdates, i: usize) bool {
        return i < self.checked.len and self.checked[i];
    }

    /// How many are checked.
    pub fn count(self: PackageUpdates) usize {
        var n: usize = 0;
        for (0..self.updates.len) |i| n += @intFromBool(self.isChecked(i));
        return n;
    }

    /// Space checks one, `a` all or none, and `s` those that close a hole.
    pub fn handleKey(self: *PackageUpdates, key: Key, area: Rect) bool {
        const n = @min(self.updates.len, self.checked.len);
        if (!self.focused or self.updates.len == 0) return false;
        const at = @min(self.selected, self.updates.len - 1);
        if (key.is(.enter)) {
            if (self.count() == 0) return false;
            self.confirmed = true;
        } else if (key.matches(' ', .{})) {
            if (at >= n) return false;
            self.checked[at] = !self.checked[at];
        } else if (key.matches('a', .{})) {
            @memset(self.checked[0..n], self.count() < n);
        } else if (key.matches('s', .{})) {
            for (self.checked[0..n], self.updates[0..n]) |*on, update| on.* = update.is_security;
        } else return rows.handleKey(self, key, self.updates.len, list(area).height);
        return true;
    }

    /// A click selects, one on the box checks, and the wheel scrolls.
    pub fn handleMouse(self: *PackageUpdates, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, list(area), self.updates.len);
        if (hit == .row and event.position().x == area.x and hit.row < self.checked.len) self.checked[hit.row] = !self.checked[hit.row];
        return hit != .none;
    }

    pub fn render(self: PackageUpdates, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.updates.len == 0) return rows.cut(rows.rowRect(area, 0), "Everything is up to date", self.meta_style.over(self.style), buf);
        const names = rows.widest(self.updates, "name", area.width / 3);
        const old = rows.widest(self.updates, "installed", area.width / 6);
        const new = rows.widest(self.updates, "available", area.width / 6);
        const inside = list(area);
        var it = rows.visible(self, self.updates.len, inside);
        while (it.next()) |row| {
            const update = self.updates[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.updates.len - 1), buf);
            const meta = self.meta_style.over(base);
            const st = (switch (update.kind) {
                .patch => self.patch_style,
                .minor => self.minor_style,
                .major => self.major_style,
            }).over(base);
            var rest = rows.left(row.rect, if (self.isChecked(row.index)) "■ " else "□ ", base, buf);
            rest = rows.column(rest, update.name, names, base, buf);
            rest = rows.left(rows.column(rest, update.installed, old, meta, buf), "→ ", meta, buf);
            rest = rows.column(rest, update.available, new, st, buf);
            rest = rows.column(rest, @tagName(update.kind), 5, st, buf);
            if (update.is_security) rest = rows.skip(rows.left(rest, "! security", self.security_style.over(base), buf), 1);
            rows.cut(rest, update.note, meta, buf);
        }
        if (inside.height == area.height) return;
        var sum: u64 = 0;
        for (self.updates, 0..) |update, i| sum +|= if (self.isChecked(i)) update.bytes else 0;
        var a: [32]u8 = undefined;
        _ = rows.leftFmt(rows.rowRect(area, area.height - 1), "{d} of {d} checked, {s}", .{ self.count(), self.updates.len, format.size(sum, &a) }, self.meta_style.over(self.style), buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "checking what to install" {
    var checked = [_]bool{ false, false };
    var list: PackageUpdates = .{ .checked = &checked, .updates = &.{
        .{ .name = "soup", .installed = "1.0", .available = "2.0", .kind = .major, .bytes = 2048 },
        .{ .name = "tea", .installed = "1.0", .available = "1.0.1", .is_security = true },
    } };
    const area: Rect = .init(0, 0, 40, 3);
    try testing.expect(!list.handleKey(.{ .code = .enter }, area));
    _ = list.handleKey(.{ .code = .{ .char = 'a' } }, area);
    try testing.expectEqual(2, list.count());
    _ = list.handleKey(.{ .code = .{ .char = 's' } }, area);
    try expectRender(testing.allocator, 40, 3, list,
        \\□ soup 1.0 → 2.0   major
        \\■ tea  1.0 → 1.0.1 patch ! security
        \\1 of 2 checked, 0 B
    );
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    try testing.expect(list.takeConfirmed());
    try testing.expect(!list.takeConfirmed());
}
