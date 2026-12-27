//! `EmptyState`: what to show in place of a list with nothing in it, and
//! what to do about it.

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

pub const EmptyState = struct {
    icon: []const u8 = "",
    title: []const u8 = "",
    message: Content = .{ .text = "" },
    /// Label of a button, or empty for none.
    action: []const u8 = "",
    focused: bool = false,
    icon_style: Style = Style.default.withDim(),
    title_style: Style = Style.default.withBold(),
    message_style: Style = Style.default.withDim(),
    button_style: Style = .{},
    focused_style: Style = Style.default.withReverse(),

    const Rows = struct { top: u16, message_y: u16, message_height: u16, button_y: u16, end: u16 };

    fn rows(self: EmptyState, area: Rect) Rows {
        var h: u16 = @intFromBool(self.icon.len > 0);
        h += @intFromBool(self.title.len > 0);
        const message_at = h;
        const message_height = if (self.message.width() == 0) 0 else self.message.wrappedHeight(area.width);
        h +|= message_height;
        const button_at = h +| 1;
        if (self.action.len > 0) h +|= 2;
        const top = area.y + (area.height -| h) / 2;
        return .{ .top = top, .message_y = top +| message_at, .message_height = message_height, .button_y = top +| button_at, .end = top +| h };
    }

    fn buttonArea(self: EmptyState, area: Rect) Rect {
        const y = self.rows(area).button_y;
        if (self.action.len == 0 or y >= area.bottom()) return .{};
        const w = @min(text.width(self.action) +| 4, area.width);
        return .init(rich.alignedX(.center, area, w), y, w, 1);
    }

    /// Returns whether Enter or Space pressed the button.
    pub fn handleKey(self: EmptyState, key: Key) bool {
        return self.focused and self.action.len > 0 and (key.is(.enter) or key.matches(' ', .{}));
    }

    /// Returns whether a left press hit the button.
    pub fn handleMouse(self: EmptyState, event: MouseEvent, area: Rect) bool {
        return event.isLeft(.press) and self.buttonArea(area).contains(event.position());
    }

    pub fn render(self: EmptyState, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const at = self.rows(area);
        var y = at.top;
        for ([_][]const u8{ self.icon, self.title }, [_]Style{ self.icon_style, self.title_style }) |part, st| {
            if (part.len == 0) continue;
            if (y < area.bottom()) (Content{ .text = part }).draw(.init(area.x, y, area.width, 1), buf, st, .center, "…");
            y += 1;
        }
        if (at.message_y < area.bottom())
            self.message.drawWrapped(.init(area.x, at.message_y, area.width, @min(at.message_height, area.bottom() - at.message_y)), buf, self.message_style, .center);
        const button = self.buttonArea(area);
        if (button.isEmpty()) return;
        const st = if (self.focused) self.focused_style else self.button_style;
        var x = button.x;
        for ([_][]const u8{ "[ ", self.action, " ]" }) |part| x = buf.setString(x, button.y, part, button.right() - x, st);
    }
};

test "an empty state is centered and has a button" {
    const testing = std.testing;
    const empty: EmptyState = .{ .icon = "∅", .title = "No orders", .message = .{ .text = "They show up here" }, .action = "New", .focused = true };
    const area: Rect = .init(0, 0, 13, 8);
    try @import("../testing.zig").expectRender(testing.allocator, 13, 8, empty,
        \\
        \\      ∅
        \\  No orders
        \\They show up
        \\    here
        \\
        \\   [ New ]
    );
    try testing.expect(empty.handleKey(.{ .code = .enter }));
    try testing.expect(empty.handleMouse(.{ .col = 3, .row = 6, .button = .left, .action = .press }, area));
    try testing.expect(!empty.handleMouse(.{ .col = 3, .row = 5, .button = .left, .action = .press }, area));
    for (0..6) |w| for (0..7) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        empty.render(buf.area, &buf);
    };
}
