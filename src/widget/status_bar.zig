//! `StatusBar`: one row with segments at the left, center and right. The
//! least important ones go first when space runs out.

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

pub const StatusSegment = struct {
    content: Content,
    style: Style = .{},
    /// The lowest is dropped first. Of equal ones, the last.
    priority: u8 = 100,
};

pub const StatusBar = struct {
    left: []const StatusSegment = &.{},
    center: []const StatusSegment = &.{},
    right: []const StatusSegment = &.{},
    style: Style = Style.default.withReverse(),
    /// Blank cells on both sides of each segment.
    padding: u16 = 1,
    separator: []const u8 = "",

    /// Segments past this many in a group are not drawn.
    pub const max_segments = 32;

    const Kept = [3]std.StaticBitSet(max_segments);

    fn groups(self: StatusBar) [3][]const StatusSegment {
        var out = [3][]const StatusSegment{ self.left, self.center, self.right };
        for (&out) |*group| group.* = group.*[0..@min(group.len, max_segments)];
        return out;
    }

    fn groupWidth(self: StatusBar, segments: []const StatusSegment, kept: std.StaticBitSet(max_segments)) u16 {
        var w: u16 = 0;
        for (segments, 0..) |segment, i| {
            if (!kept.isSet(i)) continue;
            if (w > 0) w +|= text.width(self.separator);
            w +|= segment.content.width() +| self.padding *| 2;
        }
        return w;
    }

    pub fn render(self: StatusBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(.init(area.x, area.y, area.width, 1), " ", self.style);
        const all = self.groups();
        var kept: Kept = @splat(.initFull());
        var widths: [3]u16 = undefined;
        while (true) {
            var total: u16 = 0;
            for (all, kept, &widths) |segments, set, *w| {
                w.* = self.groupWidth(segments, set);
                total +|= w.*;
            }
            if (total <= area.width) break;
            var least: ?struct { usize, usize, u8 } = null;
            for (all, 0..) |segments, g| for (segments, 0..) |segment, i| {
                if (kept[g].isSet(i) and (least == null or segment.priority <= least.?[2])) least = .{ g, i, segment.priority };
            };
            const drop = least orelse break;
            kept[drop[0]].unset(drop[1]);
        }

        const right_x = area.right() - widths[2];
        // In the middle of the bar, or pushed aside by its neighbours.
        const middle = std.math.clamp(area.x + (area.width - widths[1]) / 2, area.x + widths[0], right_x - widths[1]);
        for (all, kept, [_]u16{ area.x, middle, right_x }) |segments, set, start| {
            var x = start;
            for (segments, 0..) |segment, i| {
                if (!set.isSet(i)) continue;
                if (x > start) x = buf.setString(x, area.y, self.separator, area.right() - x, self.style);
                const st = segment.style.over(self.style);
                const w = segment.content.width();
                buf.fill(.init(x, area.y, w + self.padding * 2, 1), " ", st);
                segment.content.draw(.init(x + self.padding, area.y, w, 1), buf, st, .left, "");
                x += w + self.padding * 2;
            }
        }
    }
};

test "segments are dropped by priority" {
    const expectRender = @import("../testing.zig").expectRender;
    const gpa = std.testing.allocator;
    const bar: StatusBar = .{
        .left = &.{ .{ .content = .{ .text = "NORMAL" } }, .{ .content = .{ .text = "main" }, .priority = 20 } },
        .center = &.{.{ .content = .{ .text = "menu.zig" }, .priority = 50 }},
        .right = &.{ .{ .content = .{ .text = "utf-8" }, .priority = 10 }, .{ .content = .{ .text = "3:14" } } },
        .separator = "|",
    };
    try expectRender(gpa, 40, 1, bar, " NORMAL | main  menu.zig   utf-8 | 3:14");
    try expectRender(gpa, 32, 1, bar, " NORMAL | main  menu.zig   3:14");
    try expectRender(gpa, 25, 1, bar, " NORMAL  menu.zig   3:14");
    try expectRender(gpa, 15, 1, bar, " NORMAL   3:14");
    try expectRender(gpa, 4, 1, bar, "");
    try expectRender(gpa, 3, 1, StatusBar{}, "");
}
