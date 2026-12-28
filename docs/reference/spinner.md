# Spinner

`Spinner`: an animated activity indicator driven by tick events.

![Spinner](../screenshots/spinner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSpinner(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 18, 1), zui.Spinner{ .label = "test", .elapsed_ms = 65_000 });
    _ = try s.on(s.at(0, 1, 18, 1), zui.Spinner{ .label = "build", .elapsed_ms = 4_000, .state = .success });
    _ = try s.on(s.at(0, 2, 18, 1), zui.Spinner{ .label = "deploy", .state = .failure });
}
```

## Reference

From [`src/widget/spinner.zig`](../../src/widget/spinner.zig).

```zig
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

    /// Advances the animation. Call this from your `.tick` handler.
    pub fn tick(self: *Spinner) void;

    pub fn currentFrame(self: Spinner) []const u8;

    pub fn render(self: Spinner, area: Rect, buf: *Buffer) void;

    /// Width needed to render the spinner and its label.
    pub fn width(self: Spinner) u16;
};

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
```
