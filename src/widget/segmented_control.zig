//! `SegmentedControl`: one choice out of a few, side by side.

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

pub const SegmentedControl = struct {
    options: []const []const u8,
    selected: usize = 0,
    focused: bool = false,
    /// Give every option the same share of the area.
    stretch: bool = false,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    focused_style: Style = Style.default.withReverse().withBold(),
    border_style: Style = Style.default.withDim(),

    pub fn width(self: SegmentedControl) u16 {
        var w: u16 = 1;
        for (self.options) |option| w +|= text.width(option) +| 3;
        return w;
    }

    /// Left and Right change the choice, Home and End go to the ends.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *SegmentedControl, key: Key) bool {
        if (!self.focused or self.options.len == 0 or key.mods.ctrl or key.mods.alt) return false;
        const last = self.options.len - 1;
        self.selected = switch (key.code) {
            .left => self.selected -| 1,
            .right => @min(self.selected +| 1, last),
            .home => 0,
            .end => last,
            else => return false,
        };
        return true;
    }

    /// The cells of an option, between the lines around it.
    fn segment(self: SegmentedControl, index: usize, area: Rect) Rect {
        if (area.isEmpty()) return .{};
        var x: u32 = area.x + 1;
        for (self.options[0 .. index + 1], 0..) |option, i| {
            var w: u32 = text.width(option) + 2;
            if (self.stretch) {
                // What is left over goes to the first ones, a cell each.
                const n: u32 = @intCast(self.options.len);
                const room = @as(u32, area.width) -| (n + 1);
                w = room / n + @intFromBool(i < room % n);
            }
            if (i == index) {
                if (x >= area.right()) return .{};
                return .init(@intCast(x), area.y, @intCast(@min(w, area.right() - x)), 1);
            }
            x += w + 1;
        }
        unreachable;
    }

    /// A left press chooses the option under it. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *SegmentedControl, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press)) return false;
        for (0..self.options.len) |i| {
            if (!self.segment(i, area).contains(event.position())) continue;
            self.selected = i;
            return true;
        }
        return false;
    }

    pub fn render(self: SegmentedControl, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.options.len == 0) return;
        _ = buf.setCell(area.x, area.y, "│", self.border_style);
        for (self.options, 0..) |option, i| {
            const cells = self.segment(i, area);
            if (cells.isEmpty()) return;
            const st = if (i != self.selected) self.style else if (self.focused) self.focused_style else self.selected_style;
            buf.fill(cells, " ", st);
            const pad = @min(1, cells.width);
            (Content{ .text = option }).draw(.init(cells.x + pad, cells.y, cells.width -| 2, 1), buf, st, .center, "…");
            if (cells.right() < area.right()) _ = buf.setCell(cells.right(), area.y, "│", self.border_style);
        }
    }
};

test "a segmented control" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var sizes: SegmentedControl = .{ .options = &.{ "S", "M", "XL" }, .focused = true };
    const area: Rect = .init(0, 0, 14, 1);
    try expectRender(testing.allocator, 14, 1, sizes, "│ S │ M │ XL │");
    try testing.expectEqual(14, sizes.width());
    _ = sizes.handleKey(.{ .code = .right });
    try testing.expectEqual(1, sizes.selected);
    try testing.expect(sizes.handleMouse(.{ .col = 10, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(2, sizes.selected);
    try testing.expect(!sizes.handleMouse(.{ .col = 8, .row = 0, .button = .left, .action = .press }, area));
    sizes.stretch = true;
    try expectRender(testing.allocator, 20, 1, sizes, "│  S   │  M  │ XL  │");
    for (0..14) |w| try expectNoCrash(sizes, @intCast(w));
}

fn expectNoCrash(widget: SegmentedControl, w: u16) !void {
    var buf = try Buffer.init(std.testing.allocator, .init(0, 0, w, 1));
    defer buf.deinit();
    widget.render(buf.area, &buf);
}
