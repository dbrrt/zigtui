//! `Badge`: a short colored label, for counts and states.
//!
//! `Level` is what badges, alerts and toasts have in common.

const compact = @import("../format.zig").compact;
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

/// How good or bad some news is.
pub const Level = enum {
    neutral,
    info,
    success,
    warning,
    danger,

    pub fn symbol(self: Level) []const u8 {
        return switch (self) {
            .neutral => "•",
            .info => "i",
            .success => "✓",
            .warning => "!",
            .danger => "✗",
        };
    }

    pub fn color(self: Level) style_mod.Color {
        return switch (self) {
            .neutral => .default,
            .info => .blue,
            .success => .green,
            .warning => .yellow,
            .danger => .red,
        };
    }
};

pub const Badge = struct {
    label: []const u8 = "",
    /// Shown after the label, shortened from a thousand on.
    count: ?u64 = null,
    level: Level = .neutral,
    /// `outline` colors the text instead of the background.
    variant: enum { solid, outline } = .solid,
    /// Replaces the colors of the level.
    style: ?Style = null,

    pub fn width(self: Badge) u16 {
        var scratch: [32]u8 = undefined;
        const n = text.width(self.countText(&scratch));
        const both: u16 = @intFromBool(n > 0 and self.label.len > 0);
        return text.width(self.label) +| n +| both +| 2;
    }

    fn countText(self: Badge, out: []u8) []const u8 {
        const n = self.count orelse return "";
        if (n < 1000) return std.fmt.bufPrint(out, "{d}", .{n}) catch unreachable;
        return compact(@floatFromInt(n), out);
    }

    fn ownStyle(self: Badge) Style {
        if (self.style) |st| return st;
        const color = self.level.color();
        if (self.variant == .outline) return Style.default.withFg(color);
        return if (self.level == .neutral) Style.default.withReverse() else Style.default.withFg(.black).withBg(color);
    }

    pub fn render(self: Badge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = self.ownStyle();
        const ends: [2][]const u8 = if (self.variant == .solid) .{ " ", " " } else .{ "[", "]" };
        var scratch: [32]u8 = undefined;
        const n = self.countText(&scratch);
        var x = area.x;
        for ([_][]const u8{ ends[0], self.label, if (n.len > 0 and self.label.len > 0) " " else "", n, ends[1] }) |part|
            x = buf.setString(x, area.y, part, area.right() - x, st);
    }
};

test "badges with labels and counts" {
    const expectRender = @import("../testing.zig").expectRender;
    const badge: Badge = .{ .label = "orders", .count = 1234, .variant = .outline };
    try expectRender(std.testing.allocator, 15, 1, badge, "[orders 1.2k]");
    try std.testing.expectEqual(13, badge.width());
    try std.testing.expectEqual(3, (Badge{ .count = 7 }).width());
    try expectRender(std.testing.allocator, 3, 1, Badge{ .label = "late", .level = .danger }, " la");
}
