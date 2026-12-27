//! `Spinner`: an animated activity indicator driven by tick events.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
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
    pub const circle: Frames = .{ .frames = &.{ "◐", "◓", "◑", "◒" }, .hold = 2 };
    pub const arc: Frames = .{ .frames = &.{ "◜", "◠", "◝", "◞", "◡", "◟" }, .hold = 2 };
    pub const grow: Frames = .{ .frames = &.{ "▁", "▃", "▄", "▅", "▆", "▇", "▆", "▅", "▄", "▃" } };
    pub const snake: Frames = .{ .frames = &.{ "⣾", "⣽", "⣻", "⢿", "⡿", "⣟", "⣯", "⣷" } };
    pub const bar: Frames = .{ .frames = &.{ "[=   ]", "[==  ]", "[=== ]", "[ ===]", "[  ==]", "[   =]" }, .hold = 2 };
    pub const points: Frames = .{ .frames = &.{ "∙∙∙", "●∙∙", "∙●∙", "∙∙●" }, .hold = 3 };
};

pub const Spinner = struct {
    frames: Frames = .dot,
    /// Advanced by `tick`; indexes into the frame set.
    counter: usize = 0,
    style: Style = .{},
    /// Rendered immediately after the spinner glyph.
    label: []const u8 = "",
    /// Shown after the label, such as `1m 05s`.
    elapsed_ms: ?u64 = null,
    elapsed_style: Style = Style.default.withDim(),
    /// Once done, a sign takes the place of the animation.
    state: enum { running, success, failure } = .running,
    success_symbol: []const u8 = "✓",
    failure_symbol: []const u8 = "✗",
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),

    /// In place of the animation, with `Buffer.reduced_motion`.
    const still_symbol = "…";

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
        var x = buf.setString(area.x, area.y, if (buf.reduced_motion and self.state == .running) still_symbol else self.symbol(), area.width, switch (self.state) {
            .running => self.style,
            .success => self.success_style,
            .failure => self.error_style,
        });
        var scratch: [32]u8 = undefined;
        for ([_][]const u8{ self.label, self.elapsedText(&scratch) }, [_]Style{ self.style, self.elapsed_style }) |part, st| {
            if (part.len == 0) continue;
            x = buf.setString(x, area.y, " ", area.right() -| x, self.style);
            x = buf.setString(x, area.y, part, area.right() -| x, st);
        }
    }

    fn symbol(self: Spinner) []const u8 {
        return switch (self.state) {
            .running => self.currentFrame(),
            .success => self.success_symbol,
            .failure => self.failure_symbol,
        };
    }

    fn elapsedText(self: Spinner, scratch: []u8) []const u8 {
        return if (self.elapsed_ms) |ms| format.duration(ms, scratch) else "";
    }

    /// Width needed to render the spinner and its label.
    pub fn width(self: Spinner) u16 {
        var scratch: [32]u8 = undefined;
        var w = text.width(self.symbol());
        for ([_][]const u8{ self.label, self.elapsedText(&scratch) }) |part| {
            if (part.len > 0) w +|= 1 + text.width(part);
        }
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

test "reduced motion holds a spinner still" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 8, 1));
    defer buf.deinit();
    buf.reduced_motion = true;
    var s: Spinner = .{ .label = "wait" };
    for (0..3) |_| {
        s.tick();
        s.render(buf.area, &buf);
        try testing.expectEqualStrings("…", buf.getCell(0, 0).bytes());
    }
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

test "a finished spinner shows how it went and how long it took" {
    var spinner: Spinner = .{ .label = "build", .elapsed_ms = 65_000, .state = .success };
    try std.testing.expectEqual(14, spinner.width());
    try @import("../testing.zig").expectRender(std.testing.allocator, 20, 1, spinner, "✓ build 1m 05s");
    spinner.state = .failure;
    spinner.elapsed_ms = null;
    try @import("../testing.zig").expectRender(std.testing.allocator, 20, 1, spinner, "✗ build");
}
