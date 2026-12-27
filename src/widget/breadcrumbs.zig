//! `Breadcrumbs`: the path to the current view, as a row of badges.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Breadcrumbs = struct {
    /// Outermost first. The last one is the current view.
    items: []const []const u8,
    style: Style = Style.default.withDim(),
    active_style: Style = Style.default.withReverse(),
    open: []const u8 = " <",
    close: []const u8 = "> ",
    /// Blank columns between badges.
    gap: u16 = 1,
    /// Stands in for the crumbs left out. The outermost one then stays.
    ellipsis: []const u8 = "",

    /// Outer crumbs are dropped first, so the current view stays visible.
    pub fn render(self: Breadcrumbs, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var it = self.crumbs(area);
        while (it.next()) |crumb| {
            const st = if (crumb.index != null and crumb.index.? + 1 == self.items.len) self.active_style else self.style;
            const label = if (crumb.index) |i| self.items[i] else self.ellipsis;
            var x = crumb.x;
            for ([_][]const u8{ self.open, label, self.close }) |part|
                x = buf.setString(x, area.y, part, area.right() -| x, st);
        }
    }

    /// The index of the crumb under a left press, to go back to it. `area`
    /// is the one passed to `render`.
    pub fn handleMouse(self: Breadcrumbs, event: MouseEvent, area: Rect) ?usize {
        if (!event.isLeft(.press) or !area.contains(event.position()) or event.row != area.y) return null;
        var it = self.crumbs(area);
        while (it.next()) |crumb| {
            if (event.col >= crumb.x and event.col < crumb.x +| crumb.width) return crumb.index;
        }
        return null;
    }

    /// `index` is null for the ellipsis.
    const Crumb = struct { index: ?usize, x: u16, width: u16 };

    const Crumbs = struct {
        widget: *const Breadcrumbs,
        x: u16,
        /// First crumb after the gap.
        first: usize,
        /// What comes next: the outermost crumb, the ellipsis, or the rest.
        stage: enum { outermost, ellipsis, rest },

        fn next(self: *Crumbs) ?Crumb {
            const w = self.widget;
            const index: ?usize, const width = switch (self.stage) {
                .outermost => .{ 0, w.badgeWidth(0) },
                .ellipsis => .{ null, w.labelWidth(w.ellipsis) },
                .rest => blk: {
                    if (self.first >= w.items.len) return null;
                    defer self.first += 1;
                    break :blk .{ self.first, w.badgeWidth(self.first) };
                },
            };
            self.stage = if (self.stage == .outermost) .ellipsis else .rest;
            defer self.x +|= width +| w.gap;
            return .{ .index = index, .x = self.x, .width = width };
        }
    };

    fn crumbs(self: *const Breadcrumbs, area: Rect) Crumbs {
        var it: Crumbs = .{ .widget = self, .x = area.x, .first = 0, .stage = .rest };
        if (self.items.len == 0) return it;
        it.first = self.firstFitting(area.width);
        if (it.first == 0 or self.ellipsis.len == 0) return it;
        // Make room for the outermost one and the ellipsis.
        const reserved = self.badgeWidth(0) +| self.labelWidth(self.ellipsis) +| self.gap *| 2;
        if (reserved +| self.badgeWidth(self.items.len - 1) > area.width) return it;
        it.first = @max(self.firstFitting(area.width - reserved), 1);
        it.stage = .outermost;
        return it;
    }

    /// The first of the crumbs at the end that fit together.
    fn firstFitting(self: Breadcrumbs, width: u16) usize {
        var first = self.items.len - 1;
        var used = self.badgeWidth(first);
        while (first > 0) {
            const wider = used +| self.gap +| self.badgeWidth(first - 1);
            if (wider > width) break;
            used = wider;
            first -= 1;
        }
        return first;
    }

    fn badgeWidth(self: Breadcrumbs, i: usize) u16 {
        return self.labelWidth(self.items[i]);
    }

    fn labelWidth(self: Breadcrumbs, label: []const u8) u16 {
        return text.width(self.open) +| text.width(label) +| text.width(self.close);
    }
};

const testing = std.testing;
const harness = @import("../testing.zig");

test "breadcrumbs show the path and mark the current view" {
    const crumbs: Breadcrumbs = .{ .items = &.{ "pods", "logs" } };
    var buf = try harness.renderWidget(testing.allocator, 20, 1, crumbs);
    defer buf.deinit();
    const row = try harness.rowText(testing.allocator, &buf, 0);
    defer testing.allocator.free(row);
    try testing.expectEqualStrings(" <pods>   <logs>", row);
    try testing.expect(buf.getCell(1, 0).style.eql(crumbs.style));
    try testing.expect(buf.getCell(11, 0).style.eql(crumbs.active_style));
}

test "breadcrumbs keep the current view when narrow" {
    const crumbs: Breadcrumbs = .{ .items = &.{ "pods", "logs" } };
    try harness.expectRender(testing.allocator, 12, 1, crumbs, " <logs>");
    try harness.expectRender(testing.allocator, 4, 1, crumbs, " <lo");
    try harness.expectRender(testing.allocator, 4, 1, Breadcrumbs{ .items = &.{} }, "");
}

test "a long path is shortened in the middle, and crumbs can be clicked" {
    const path: Breadcrumbs = .{ .items = &.{ "home", "food", "asia", "ramen" }, .open = "", .close = "", .ellipsis = "…" };
    const area: Rect = .init(0, 0, 18, 1);
    try @import("../testing.zig").expectRender(std.testing.allocator, 18, 1, path, "home … asia ramen");
    try @import("../testing.zig").expectRender(std.testing.allocator, 7, 1, path, "ramen");
    var press: MouseEvent = .{ .col = 8, .row = 0, .button = .left, .action = .press };
    try std.testing.expectEqual(2, path.handleMouse(press, area));
    press.col = 5;
    try std.testing.expectEqual(null, path.handleMouse(press, area));
    press.col = 3;
    try std.testing.expectEqual(0, path.handleMouse(press, area));
    try std.testing.expectEqual(null, (Breadcrumbs{ .items = &.{} }).handleMouse(press, area));
}
