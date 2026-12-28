# LogView

`LogView`: the last lines of a log, by level, with a filter.

The lines live in a `LogRing`, in memory you give it. When that is full
the oldest go:

```zig
var bytes: [64 * 1024]u8 = undefined;
var entries: [1000]zui.LogEntry = undefined;
var ring: zui.LogRing = .{ .bytes = &bytes, .entries = &entries };
ring.push(.info, "listening on :8080");
```

![LogView](../screenshots/log_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLogView(s: *Stage) !void {
    const bytes = try s.once(@as([512]u8, undefined));
    const entries = try s.once(@as([16]zui.LogEntry, undefined));
    const ring = try s.keep(@as(zui.LogRing, .{ .bytes = bytes, .entries = entries }));
    if (s.first) {
        ring.push(.info, "order 41 paid");
        ring.push(.debug, "kitchen queue: 3");
        ring.push(.warn, "order 42 is late");
        ring.push(.err, "order 43: no more noodles");
    }
    const log = try s.keep(@as(zui.LogView, .{ .ring = ring }));
    if (s.first) {
        for ("order") |c| _ = log.filter.handleKey(.{ .code = .{ .char = c } });
    }
    try s.show(log, s.area);
}
```

## Reference

From [`src/widget/log_view.zig`](../../src/widget/log_view.zig).

```zig
pub const LogView = struct {
    ring: *const LogRing,
    /// Lines below this level are hidden.
    min_level: LogLevel = .trace,
    filter: Filter = .{},
    /// Whether keys go to the filter. `/` starts that.
    searching: bool = false,
    /// Stay at the end as lines come in.
    follow: bool = true,
    /// Number of the line at the top, while not following.
    top: u64 = 0,
    focused: bool = true,
    /// Write the level before each line.
    show_level: bool = true,
    style: Style = .{},
    debug_style: Style = Style.default.withDim(),
    info_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red).withBold(),
    match_style: Style = Style.default.withReverse(),
    help_style: Style = Style.default.withDim(),

    /// Lines that the level and the filter let through.
    pub fn count(self: *const LogView) usize;

    /// Up, Down, paging, Home and End scroll, and going to the end follows
    /// it again. `/` types a filter, Enter keeps it and Escape drops it.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *LogView, key: Key, area: Rect) bool;

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *LogView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LogView, area: Rect, buf: *Buffer) void;
};

pub const LogLevel = enum {
    trace,
    debug,
    info,
    warn,
    err,

    pub fn from(level: std.log.Level) LogLevel;
};

pub const LogEntry = struct {
    level: LogLevel,
    start: usize,
    len: usize,
};

/// A fixed number of lines, numbered from 0 as they come in.
pub const LogRing = struct {
    /// Holds the text. A longer line than this is cut.
    bytes: []u8,
    /// Holds one element per line.
    entries: []LogEntry,
    /// The oldest line still there, and the next one to come.
    first: u64 = 0,
    next: u64 = 0,
    write: usize = 0,

    /// Adds text, one entry per line of it.
    pub fn push(self: *LogRing, level: LogLevel, content: []const u8) void;

    pub fn clear(self: *LogRing) void;

    pub const Line = struct { level: LogLevel, text: []const u8 };

    /// The line with this number, or null when it is gone or yet to come.
    pub fn get(self: *const LogRing, number: u64) ?Line;
};
```
