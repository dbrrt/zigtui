//! `Banner`: a full-width top announcement or maintenance strip with a level
//! marker, optional action button, and dismiss control.

const Level = @import("badge.zig").Level;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const BannerRequest = enum { action, dismiss };

pub const Banner = struct {
    title: []const u8 = "",
    message: []const u8 = "",
    action_label: []const u8 = "",
    level: Level = .info,
    dismissible: bool = true,
    is_open: bool = true,
    request: ?BannerRequest = null,
    focused: bool = false,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    button_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const close_label = "[×]";

    /// Rows occupied by the banner (`1` while open, `0` once dismissed).
    pub fn height(self: Banner) u16 {
        return @intFromBool(self.is_open);
    }

    /// Pending `.action` or `.dismiss` request, once.
    pub fn takeRequest(self: *Banner) ?BannerRequest {
        return rows.take(&self.request);
    }

    fn closeRect(self: Banner, top: Rect) Rect {
        if (!self.dismissible or top.isEmpty()) return .{};
        const w = text.width(close_label);
        if (top.width < w +| 4) return .{};
        return .init(top.right() - w, top.y, w, 1);
    }

    fn actionRect(self: Banner, top: Rect) Rect {
        if (self.action_label.len == 0 or top.isEmpty()) return .{};
        const close = self.closeRect(top);
        const avail = if (close.isEmpty()) top.width else top.width -| (close.width +| 1);
        const w = text.width(self.action_label) +| 2;
        if (avail < w +| 6) return .{};
        const right_edge = if (close.isEmpty()) top.right() else close.x - 1;
        return .init(right_edge - w, top.y, w, 1);
    }

    /// Enter or Space triggers the action (or dismisses if none); Escape or `x`
    /// dismisses when `dismissible`.
    pub fn handleKey(self: *Banner, key: Key) bool {
        if (!self.is_open or !self.focused) return false;
        if (key.is(.enter) or key.matches(' ', .{})) {
            if (self.action_label.len > 0) {
                self.request = .action;
                return true;
            }
            if (self.dismissible) {
                self.is_open = false;
                self.request = .dismiss;
                return true;
            }
        }
        if (self.dismissible and (key.is(.escape) or key.matches('x', .{}))) {
            self.is_open = false;
            self.request = .dismiss;
            return true;
        }
        return false;
    }

    /// Left-clicking the action button or `[×]` fires the matching request.
    pub fn handleMouse(self: *Banner, event: MouseEvent, area: Rect) bool {
        if (!self.is_open or !event.isLeft(.press) or area.isEmpty()) return false;
        const top = rows.rowRect(area, 0);
        const close = self.closeRect(top);
        if (!close.isEmpty() and close.contains(event.position())) {
            self.is_open = false;
            self.request = .dismiss;
            return true;
        }
        const act = self.actionRect(top);
        if (!act.isEmpty() and act.contains(event.position())) {
            self.request = .action;
            return true;
        }
        return false;
    }

    pub fn render(self: Banner, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        const top = rows.rowRect(area, 0);
        buf.fill(top, " ", self.style);

        const level_st = Style.default.withFg(self.level.color()).over(self.style);
        const close = self.closeRect(top);
        const act = self.actionRect(top);

        var right_limit = top.right();
        if (!close.isEmpty()) {
            const close_st = if (self.focused and act.isEmpty())
                self.selected_style.over(self.style)
            else
                self.meta_style.over(self.style);
            _ = rows.left(close, close_label, close_st, buf);
            right_limit = close.x -| 1;
        }
        if (!act.isEmpty()) {
            const act_st = if (self.focused)
                self.selected_style.over(self.style)
            else
                self.button_style.over(level_st);
            var r = rows.left(act, "[", act_st, buf);
            r = rows.left(r, self.action_label, act_st, buf);
            _ = rows.left(r, "]", act_st, buf);
            right_limit = act.x -| 1;
        }

        var rest: Rect = .init(top.x, top.y, right_limit -| top.x, 1);
        const rail_st = if (self.focused and act.isEmpty() and close.isEmpty())
            self.selected_style.over(level_st)
        else
            level_st.withBold();
        rest = rows.left(rest, "┃ ", rail_st, buf);
        rest = rows.left(rest, self.level.symbol(), rail_st, buf);
        rest = rows.skip(rest, 1);
        if (self.title.len > 0) {
            rest = rows.left(rest, self.title, self.title_style.over(level_st), buf);
            if (self.message.len > 0) rest = rows.left(rest, " · ", self.meta_style.over(self.style), buf);
        }
        rows.cut(rest, self.message, self.style, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "banner renders level, message, action and dismiss" {
    var banner: Banner = .{
        .title = "Prep mode",
        .message = "Online orders paused until 17:00",
        .action_label = "Resume",
        .level = .warning,
        .focused = true,
    };
    try expectRender(
        testing.allocator,
        62,
        1,
        banner,
        "┃ ! Prep mode · Online orders paused until 17:00  [Resume] [×]",
    );
    try testing.expect(banner.handleKey(.{ .code = .enter }));
    try testing.expectEqual(BannerRequest.action, banner.takeRequest().?);
    try testing.expect(banner.handleKey(.{ .code = .escape }));
    try testing.expect(!banner.is_open);
    try testing.expectEqual(BannerRequest.dismiss, banner.takeRequest().?);
    try expectRender(testing.allocator, 62, 1, banner, "");
    try expectRender(testing.allocator, 0, 0, Banner{}, "");
    try expectRender(testing.allocator, 1, 1, Banner{ .message = "hi" }, "┃");
}
