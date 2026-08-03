//! `Spinner`: an animated activity indicator driven by tick events.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// A named set of animation frames.
pub const Frames = struct {
    frames: []const []const u8,
    /// Ticks to hold each frame; higher is slower.
    hold: u8 = 1,

    pub const dot: Frames = .{
        .frames = &.{ "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" },
    };
    pub const line: Frames = .{ .frames = &.{ "|", "/", "-", "\\" }, .hold = 2 };
    pub const bounce: Frames = .{ .frames = &.{ "⠁", "⠂", "⠄", "⠂" }, .hold = 3 };
    pub const pulse: Frames = .{ .frames = &.{ "█", "▓", "▒", "░" }, .hold = 2 };
    pub const points: Frames = .{ .frames = &.{ "∙∙∙", "●∙∙", "∙●∙", "∙∙●" }, .hold = 3 };
};

pub const Spinner = struct {
    frames: Frames = .dot,
    /// Advanced by `tick`; indexes into the frame set.
    counter: usize = 0,
    style: Style = .{},
    /// Rendered immediately after the spinner glyph.
    label: []const u8 = "",

    /// Advances the animation. Call this from your `.tick` handler.
    pub fn tick(self: *Spinner) void {
        self.counter +%= 1;
    }

    pub fn currentFrame(self: Spinner) []const u8 {
        if (self.frames.frames.len == 0) return "";
        const hold = @max(self.frames.hold, 1);
        return self.frames.frames[(self.counter / hold) % self.frames.frames.len];
    }

    pub fn render(self: Spinner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const frame = self.currentFrame();
        var x = buf.setString(area.x, area.y, frame, area.width, self.style);
        if (self.label.len > 0) {
            x = buf.setString(x, area.y, " ", area.right() -| x, self.style);
            _ = buf.setString(x, area.y, self.label, area.right() -| x, self.style);
        }
    }

    /// Width needed to render the spinner and its label.
    pub fn width(self: Spinner) u16 {
        var w = text.width(self.currentFrame());
        if (self.label.len > 0) w += 1 + text.width(self.label);
        return w;
    }
};

const testing = std.testing;

test "spinner advances through its frames" {
    var s = Spinner{ .frames = .{ .frames = &.{ "a", "b" } } };
    try testing.expectEqualStrings("a", s.currentFrame());
    s.tick();
    try testing.expectEqualStrings("b", s.currentFrame());
    s.tick();
    try testing.expectEqualStrings("a", s.currentFrame());
}

test "hold slows the animation down" {
    var s = Spinner{ .frames = .{ .frames = &.{ "a", "b" }, .hold = 3 } };
    s.tick();
    s.tick();
    try testing.expectEqualStrings("a", s.currentFrame());
    s.tick();
    try testing.expectEqualStrings("b", s.currentFrame());
}

test "spinner renders its label after the glyph" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 1));
    defer buf.deinit();

    const s = Spinner{ .frames = .{ .frames = &.{"*"} }, .label = "loading" };
    s.render(buf.area, &buf);

    try testing.expectEqualStrings("*", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("l", buf.getCell(2, 0).bytes());
    try testing.expectEqual(@as(u16, 9), s.width());
}

test "an empty frame set does not crash" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 4, 1));
    defer buf.deinit();
    (Spinner{ .frames = .{ .frames = &.{} } }).render(buf.area, &buf);
}
