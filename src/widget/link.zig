//! `Link`: text that opens something.
//!
//! Terminals with support for OSC 8 make it clickable by themselves. For the
//! others, open `url` when `handleKey` or `handleMouse` says so.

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

pub const Link = struct {
    url: []const u8,
    /// Defaults to the address.
    label: ?Content = null,
    focused: bool = false,
    style: Style = Style.default.withFg(.blue).withUnderline(),
    focused_style: Style = Style.default.withReverse(),
    /// Also write the address after a label, for terminals without links.
    show_url: bool = false,
    help_style: Style = Style.default.withDim(),

    fn content(self: Link) Content {
        return self.label orelse .{ .text = self.url };
    }

    pub fn width(self: Link) u16 {
        const label = self.content().width();
        return if (self.show_url and self.label != null) label +| text.width(self.url) +| 3 else label;
    }

    /// Enter opens it. Returns whether to do so.
    pub fn handleKey(self: Link, key: Key) bool {
        return self.focused and key.is(.enter);
    }

    /// Returns whether a left press on the text says to open it.
    pub fn handleMouse(self: Link, event: MouseEvent, area: Rect) bool {
        return event.isLeft(.press) and area.contains(event.position()) and
            event.row == area.y and event.col - area.x < self.width();
    }

    pub fn render(self: Link, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const row: Rect = .init(area.x, area.y, area.width, 1);
        const st = if (self.focused) self.focused_style.over(self.style) else self.style;
        self.content().draw(row, buf, st, .left, "…");
        const w = @min(self.content().width(), area.width);
        buf.setLink(.init(row.x, row.y, w, 1), self.url);
        if (!self.show_url or self.label == null) return;
        var x = row.x + w;
        for ([_][]const u8{ " (", self.url, ")" }) |part| x = buf.setString(x, row.y, part, row.right() - x, self.help_style);
    }
};

test "a link carries its address" {
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, 20, 1));
    defer buf.deinit();
    var link: Link = .{ .url = "https://zig.guide", .label = .{ .text = "guide" }, .focused = true };
    link.render(buf.area, &buf);
    try std.testing.expectEqualStrings("https://zig.guide", buf.linkUrl(buf.getCell(4, 0).link).?);
    try std.testing.expectEqual(null, buf.linkUrl(buf.getCell(5, 0).link));
    try std.testing.expect(link.handleKey(.{ .code = .enter }));
    try std.testing.expect(link.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, buf.area));
    try std.testing.expect(!link.handleMouse(.{ .col = 5, .row = 0, .button = .left, .action = .press }, buf.area));
    link.show_url = true;
    try std.testing.expectEqual(25, link.width());
    try @import("../testing.zig").expectRender(std.testing.allocator, 25, 1, link, "guide (https://zig.guide)");
}
