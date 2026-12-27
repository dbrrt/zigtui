//! `Skeleton`: gray shapes in place of content that is still loading.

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

pub const Skeleton = struct {
    shape: enum {
        /// Lines of uneven length.
        text,
        /// A sign and a line per item.
        list,
        /// All of the area.
        block,
    } = .text,
    /// Count this up on every tick to have a gleam pass over it.
    step: ?usize = null,
    symbol: []const u8 = "▒",
    style: Style = Style.default.withDim(),
    accent_style: Style = .{},

    pub fn render(self: Skeleton, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        for (0..area.height) |i| {
            const y = area.y + @as(u16, @intCast(i));
            // Lengths that look like a text, and are the same on each frame.
            const share: u32 = ([_]u8{ 95, 80, 90, 55, 85, 70 })[i % 6];
            const length: u16 = @intCast(@max(1, @as(u32, area.width) * share / 100));
            switch (self.shape) {
                .text => self.bar(area, .init(area.x, y, length, 1), buf),
                .block => self.bar(area, .init(area.x, y, area.width, 1), buf),
                .list => {
                    self.bar(area, .init(area.x, y, @min(2, area.width), 1), buf);
                    if (area.width > 3) self.bar(area, .init(area.x + 3, y, @max(1, length -| 3), 1), buf);
                },
            }
        }
    }

    fn bar(self: Skeleton, area: Rect, row: Rect, buf: *Buffer) void {
        buf.fill(row, self.symbol, self.style);
        const step = self.step orelse return;
        if (buf.reduced_motion) return;
        // A slanted band, which leaves for a while before it comes back.
        const at = step % (@as(usize, area.width) * 2) + area.x;
        const lead = at -| (row.y - area.y);
        const band: Rect = .init(std.math.lossyCast(u16, lead -| 3), row.y, 4, 1);
        buf.fill(row.intersection(band), self.symbol, self.accent_style);
    }
};

test "shapes of a skeleton" {
    const expectRender = @import("../testing.zig").expectRender;
    const gpa = std.testing.allocator;
    try expectRender(gpa, 10, 4, Skeleton{}, "▒▒▒▒▒▒▒▒▒\n▒▒▒▒▒▒▒▒\n▒▒▒▒▒▒▒▒▒\n▒▒▒▒▒");
    try expectRender(gpa, 10, 2, Skeleton{ .shape = .list, .step = 4 }, "▒▒ ▒▒▒▒▒▒\n▒▒ ▒▒▒▒▒");
    for (0..40) |step| try expectRender(gpa, 2, 1, Skeleton{ .shape = .block, .step = step }, "▒▒");
    var buf = try Buffer.init(gpa, .init(0, 0, 10, 1));
    defer buf.deinit();
    (Skeleton{ .shape = .block, .step = 5 }).render(buf.area, &buf);
    try std.testing.expect(buf.getCell(1, 0).style.mods.dim and !buf.getCell(5, 0).style.mods.dim);
}
