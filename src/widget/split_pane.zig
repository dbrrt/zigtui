//! `SplitPane`: two panes with a divider that can be moved.
//!
//! Render your widgets into `panes(area).first` and `.second`. The position
//! is a share of the space, so it survives a resize.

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

pub const SplitPane = struct {
    /// `horizontal` puts the panes side by side.
    direction: geometry.Direction = .horizontal,
    /// Share of the first pane, from 0 to 1.
    ratio: f32 = 0.5,
    /// Cells a pane keeps, as long as there is room for both.
    min_first: u16 = 1,
    min_second: u16 = 1,
    /// Whether `handleKey` reacts. The divider then stands out.
    focused: bool = false,
    style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withBold(),
    dragging: bool = false,

    pub const Panes = struct { first: Rect, divider: Rect, second: Rect };

    fn length(self: SplitPane, area: Rect) u16 {
        return (if (self.direction == .horizontal) area.width else area.height) -| 1;
    }

    fn clampFirst(self: SplitPane, first: u16, total: u16) u16 {
        const least = @min(self.min_first, total);
        return @max(@min(first, total -| self.min_second), least);
    }

    pub fn panes(self: SplitPane, area: Rect) Panes {
        const total = self.length(area);
        const share = if (std.math.isNan(self.ratio)) 0.5 else std.math.clamp(self.ratio, 0, 1);
        const n = self.clampFirst(@intFromFloat(@round(share * @as(f32, @floatFromInt(total)))), total);
        const line: u16 = @intFromBool(!area.isEmpty());
        return switch (self.direction) {
            .horizontal => .{
                .first = .init(area.x, area.y, n, area.height),
                .divider = .init(area.x + n, area.y, line, area.height),
                .second = .init(area.x + n + line, area.y, total - n, area.height),
            },
            .vertical => .{
                .first = .init(area.x, area.y, area.width, n),
                .divider = .init(area.x, area.y + n, area.width, line),
                .second = .init(area.x, area.y + n + line, area.width, total - n),
            },
        };
    }

    fn moveTo(self: *SplitPane, first: u16, area: Rect) void {
        const total = self.length(area);
        if (total == 0) return;
        self.ratio = @as(f32, @floatFromInt(self.clampFirst(first, total))) / @as(f32, @floatFromInt(total));
    }

    /// Arrows along the direction move the divider, and Home and End take it
    /// to its limits. Returns whether the key was consumed. `area` is the
    /// one passed to `render`.
    pub fn handleKey(self: *SplitPane, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const p = self.panes(area);
        const across = self.direction == .horizontal;
        const first = if (across) p.first.width else p.first.height;
        if (key.is(if (across) .left else .up)) {
            self.moveTo(first -| 1, area);
        } else if (key.is(if (across) .right else .down)) {
            self.moveTo(first +| 1, area);
        } else if (key.is(.home)) {
            self.moveTo(0, area);
        } else if (key.is(.end)) {
            self.moveTo(std.math.maxInt(u16), area);
        } else return false;
        return true;
    }

    /// Dragging the divider moves it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *SplitPane, event: MouseEvent, area: Rect) bool {
        if (event.isLeft(.press) and self.panes(area).divider.contains(event.position())) {
            self.dragging = true;
            return true;
        }
        if (!self.dragging) return false;
        if (!event.isLeft(.drag)) {
            self.dragging = false;
            return event.isLeft(.release);
        }
        self.moveTo(if (self.direction == .horizontal) event.col -| area.x else event.row -| area.y, area);
        return true;
    }

    /// Draws the divider only.
    pub fn render(self: SplitPane, area: Rect, buf: *Buffer) void {
        const st = if (self.focused or self.dragging) self.focused_style else self.style;
        buf.fill(self.panes(area).divider, if (self.direction == .horizontal) "│" else "─", st);
    }
};

const testing = std.testing;

test "the divider moves by key and mouse, within limits" {
    var split: SplitPane = .{ .focused = true, .min_first = 2, .min_second = 3 };
    const area: Rect = .init(1, 0, 11, 2);
    try testing.expectEqual(Rect.init(1, 0, 5, 2), split.panes(area).first);
    try testing.expectEqual(Rect.init(7, 0, 5, 2), split.panes(area).second);
    try testing.expect(split.handleKey(.{ .code = .left }, area));
    try testing.expectEqual(4, split.panes(area).first.width);
    _ = split.handleKey(.{ .code = .end }, area);
    try testing.expectEqual(3, split.panes(area).second.width);
    try testing.expect(!split.handleKey(.{ .code = .up }, area));

    try testing.expect(split.handleMouse(.{ .col = 8, .row = 1, .button = .left, .action = .press }, area));
    try testing.expect(split.handleMouse(.{ .col = 0, .row = 5, .button = .left, .action = .drag }, area));
    try testing.expectEqual(2, split.panes(area).first.width);
    try testing.expect(split.handleMouse(.{ .col = 0, .row = 5, .button = .left, .action = .release }, area));
    try testing.expect(!split.handleMouse(.{ .col = 0, .row = 5, .button = .left, .action = .drag }, area));
}

test "every size gives panes that fill the area" {
    for (0..8) |n| {
        const split: SplitPane = .{ .direction = .vertical, .min_first = 3, .min_second = 3 };
        const p = split.panes(.init(0, 0, 4, @intCast(n)));
        try testing.expectEqual(n, p.first.height + p.divider.height + p.second.height);
    }
    try @import("../testing.zig").expectRender(testing.allocator, 3, 3, SplitPane{ .direction = .vertical }, "\n───");
}
