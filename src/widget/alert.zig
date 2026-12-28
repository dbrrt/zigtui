//! `Alert`: a message within the page, with a level, and a key to dismiss it.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Level = @import("badge.zig").Level;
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

pub const Alert = struct {
    title: []const u8 = "",
    message: Content = .{ .text = "" },
    level: Level = .info,
    /// Whether it can be dismissed. `open` is then false.
    dismissible: bool = false,
    is_open: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    /// Drawn over the color of the level.
    border_style: Style = .{},
    title_style: Style = Style.default.withBold(),
    message_style: Style = .{},

    /// Columns taken by the border, the symbol and the blanks around them.
    const left = 4;

    /// Rows it needs at this width. None once dismissed.
    pub fn height(self: Alert, width: u16) u16 {
        if (!self.is_open) return 0;
        const body = if (self.message.width() == 0) 0 else self.message.wrappedHeight(width -| (left + 2));
        return @max(1, body +| @intFromBool(self.title.len > 0)) +| 2;
    }

    /// Escape, or Enter, dismisses it while focused. Returns whether the key
    /// was consumed.
    pub fn handleKey(self: *Alert, key: Key) bool {
        if (!self.is_open or !self.focused or !self.dismissible) return false;
        if (!key.is(.escape) and !key.is(.enter)) return false;
        self.is_open = false;
        return true;
    }

    /// A left press on the × dismisses it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Alert, event: MouseEvent, area: Rect) bool {
        if (!self.is_open or !self.dismissible or !event.isLeft(.press) or area.width < 5) return false;
        if (event.row != area.y or event.col != area.right() - 3) return false;
        self.is_open = false;
        return true;
    }

    pub fn render(self: Alert, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        const color = Style.default.withFg(self.level.color());
        var line = self.border_style.over(color);
        if (self.focused) line = line.withBold();
        (Block{ .borders = self.borders, .style = line }).render(area, buf);
        if (self.dismissible and area.width >= 5) _ = buf.setString(area.right() - 4, area.y, " × ", 3, line);
        if (area.width <= left + 2 or area.height <= 2) return;
        _ = buf.setString(area.x + 2, area.y + 1, self.level.symbol(), 1, color.withBold());
        var body: Rect = .init(area.x + left, area.y + 1, area.width - left - 2, area.height - 2);
        if (self.title.len > 0) {
            (Content{ .text = self.title }).draw(.init(body.x, body.y, body.width, 1), buf, self.title_style.over(color), .left, "…");
            body.y += 1;
            body.height -= 1;
        }
        self.message.drawWrapped(body, buf, self.message_style, .left);
    }
};

test "an alert wraps and can be dismissed" {
    const testing = std.testing;
    var alert: Alert = .{ .title = "Late", .message = .{ .text = "Order 42 waits" }, .level = .warning, .dismissible = true, .focused = true };
    const area: Rect = .init(0, 0, 15, 5);
    try testing.expectEqual(5, alert.height(15));
    try @import("../testing.zig").expectRender(testing.allocator, 15, 5, alert,
        \\╭────────── × ╮
        \\│ ! Late      │
        \\│   Order 42  │
        \\│   waits     │
        \\╰─────────────╯
    );
    try testing.expect(!alert.handleMouse(.{ .col = 3, .row = 0, .button = .left, .action = .press }, area));
    try testing.expect(alert.handleMouse(.{ .col = 12, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(0, alert.height(15));
    alert.is_open = true;
    try testing.expect(alert.handleKey(.{ .code = .escape }));
    try testing.expect(!alert.handleKey(.{ .code = .escape }));
    for (0..8) |w| for (0..4) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        alert.is_open = true;
        alert.render(buf.area, &buf);
        _ = alert.height(@intCast(w));
    };
}
