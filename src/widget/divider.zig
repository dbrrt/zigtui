//! `Divider`: a horizontal or vertical rule with an optional label.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Divider = struct {
    direction: geometry.Direction = .horizontal,
    /// Written on a horizontal rule.
    label: ?Content = null,
    alignment: rich.Alignment = .center,
    /// Defaults to a thin line in the direction.
    symbol: []const u8 = "",
    style: Style = Style.default.withDim(),
    label_style: Style = .{},

    pub fn render(self: Divider, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        if (self.direction == .vertical) {
            buf.fill(.init(area.x, area.y, 1, area.height), if (self.symbol.len > 0) self.symbol else "│", self.style);
            return;
        }
        buf.fill(.init(area.x, area.y, area.width, 1), if (self.symbol.len > 0) self.symbol else "─", self.style);
        const label = self.label orelse return;
        // A bit of line stays visible on both sides.
        if (area.width < 7) return;
        const w = @min(label.width(), area.width - 6);
        const x = rich.alignedX(self.alignment, .init(area.x + 2, area.y, area.width - 4, 1), w + 2);
        buf.fill(.init(x, area.y, w + 2, 1), " ", self.label_style);
        label.draw(.init(x + 1, area.y, w, 1), buf, self.label_style, .left, "…");
    }
};

test "dividers with and without a label" {
    const expectRender = @import("../testing.zig").expectRender;
    const gpa = std.testing.allocator;
    try expectRender(gpa, 11, 1, Divider{ .label = .{ .text = "or" } }, "─── or ────");
    try expectRender(gpa, 11, 1, Divider{ .label = .{ .text = "yesterday" }, .alignment = .left }, "── yest… ──");
    try expectRender(gpa, 4, 1, Divider{ .label = .{ .text = "or" } }, "────");
    try expectRender(gpa, 2, 2, Divider{ .direction = .vertical, .symbol = "┊" }, "┊\n┊");
}
