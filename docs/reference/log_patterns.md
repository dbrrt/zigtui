# LogPatterns

`LogPatterns`: lines of a log that differ only in some places, counted
together.

![LogPatterns](../screenshots/log_patterns.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLogPatterns(s: *Stage) !void {
    try s.widget(zui.ops.LogPatterns{
        .selected = 1,
        .patterns = &.{
            .{ .text = "served order <*> to table <*> in <*>", .count = 81_480, .history = &.{ 4, 6, 9, 14, 20, 22, 18, 12, 9, 7 } },
            .{ .text = "retry <*> of order <*>: kitchen is busy", .count = 1_920, .level = .warning, .history = &.{ 0, 0, 1, 1, 3, 9, 24, 30, 28, 11 } },
            .{ .text = "table <*> has no waiter", .count = 214, .level = .warning, .history = &.{ 2, 1, 3, 2, 2, 1, 4, 2, 3, 2 } },
            .{ .text = "payment <*> failed: <*>", .count = 12, .level = .danger, .is_new = true, .history = &.{ 0, 0, 0, 0, 0, 0, 0, 1, 4, 7 } },
        },
    });
}
```

## Reference

From [`src/widget/log_patterns.zig`](../../src/widget/log_patterns.zig).

```zig
pub const LogPatterns = struct {
    patterns: []const LogPattern = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    /// Columns for the history.
    history_width: u16 = 10,
    focused: bool = true,
    style: Style = .{},
    hole_style: Style = Style.default.withFg(.cyan),
    history_style: Style = Style.default.withFg(.blue),
    new_style: Style = Style.default.withFg(.magenta).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The pattern whose lines to show, once.
    pub fn takeOpened(self: *LogPatterns) ?usize;

    /// The arrow and paging keys move, and Enter opens a pattern.
    pub fn handleKey(self: *LogPatterns, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *LogPatterns, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LogPatterns, area: Rect, buf: *Buffer) void;
};

pub const LogPattern = struct {
    /// `<*>` stands for what differs.
    text: []const u8,
    count: u64 = 0,
    level: Level = .neutral,
    /// How many there were over time, the latest last.
    history: []const u64 = &.{},
    /// It was not there before.
    is_new: bool = false,
};
```
