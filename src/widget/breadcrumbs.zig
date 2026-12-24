//! `Breadcrumbs`: the path to the current view, as a row of badges.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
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

    /// Outer crumbs are dropped first, so the current view stays visible.
    pub fn render(self: Breadcrumbs, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.items.len == 0) return;

        var first = self.items.len - 1;
        var used = self.badgeWidth(first);
        while (first > 0) {
            const wider = used +| self.gap +| self.badgeWidth(first - 1);
            if (wider > area.width) break;
            used = wider;
            first -= 1;
        }

        var x = area.x;
        for (self.items[first..], first..) |item, i| {
            const st = if (i + 1 == self.items.len) self.active_style else self.style;
            for ([_][]const u8{ self.open, item, self.close }) |part|
                x = buf.setString(x, area.y, part, area.right() -| x, st);
            x +|= self.gap;
        }
    }

    fn badgeWidth(self: Breadcrumbs, i: usize) u16 {
        return text.width(self.open) +| text.width(self.items[i]) +| text.width(self.close);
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
