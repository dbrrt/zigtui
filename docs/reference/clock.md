# Clock

`Clock`: the time, a stopwatch or a countdown in large digits.

![Clock](../screenshots/clock.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawClock(s: *Stage) !void {
    try s.widget(zui.Clock{ .ms = (19 * 3600 + 42 * 60 + 8) * 1000 });
}
```

## Reference

From [`src/widget/clock.zig`](../../src/widget/clock.zig).

```zig
pub const Clock = struct {
    /// Milliseconds: since midnight, run so far, or left.
    ms: u64 = 0,
    mode: Mode = .time,
    /// Whether `advance` changes it.
    running: bool = true,
    /// What `reset` goes back to, such as the length of a countdown.
    initial_ms: u64 = 0,
    show_seconds: bool = true,
    twelve_hour: bool = false,
    focused: bool = false,
    alignment: rich.Alignment = .center,
    style: Style = .{},
    /// For a countdown that is over.
    done_style: Style = Style.default.withFg(.red),

    pub const Mode = enum { time, stopwatch, countdown };

    pub fn stopwatch() Clock;

    pub fn countdown(ms: u64) Clock;

    /// Call it on each tick with the time that went by.
    pub fn advance(self: *Clock, elapsed_ms: u64) void;

    pub fn isDone(self: *const Clock) bool;

    pub fn reset(self: *Clock) void;

    /// Space starts and stops, and r resets. The time of day has neither.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Clock, key: Key) bool;

    /// The digits as text. `out` needs 32 bytes.
    pub fn write(self: *const Clock, out: []u8) []const u8;

    /// As large as fits, down to plain text.
    pub fn render(self: Clock, area: Rect, buf: *Buffer) void;
};
```
