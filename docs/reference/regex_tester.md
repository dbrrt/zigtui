# RegexTester

`RegexTester`: a pattern, a text with the matches in it marked, and the
groups of the selected match. The application does the matching.

![RegexTester](../screenshots/regex_tester.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRegexTester(s: *Stage) !void {
    const pattern = try s.once(zui.TextInput.init(s.arena));
    if (s.first) try pattern.setText("(\\w+) for (\\d+)");
    try s.widget(zui.code.RegexTester{
        .pattern = pattern,
        .flags = "g",
        .text = "ramen for 2, no egg\ntea, soup for 4",
        .matches = &.{
            .{ .start = 0, .end = 11, .groups = &.{ .{ .name = "1", .range = .{ 0, 5 } }, .{ .name = "2", .range = .{ 10, 11 } } } },
            .{ .start = 25, .end = 35, .groups = &.{ .{ .name = "1", .range = .{ 25, 29 } }, .{ .name = "2", .range = .{ 34, 35 } } } },
        },
    });
}
```

## Reference

From [`src/widget/regex_tester.zig`](../../src/widget/regex_tester.zig).

```zig
pub const RegexTester = struct {
    pattern: *TextInput,
    /// Shown after the pattern, such as `gi`.
    flags: []const u8 = "",
    text: []const u8 = "",
    /// In order, and not overlapping.
    matches: []const RegexMatch = &.{},
    /// What is wrong with the pattern, and at which byte.
    problem: []const u8 = "",
    problem_at: ?usize = null,
    selected: usize = 0,
    focused: bool = true,
    changed: bool = false,
    style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    problem_style: Style = Style.default.withFg(.red),
    match_style: Style = Style.default.withFg(.green).withUnderline(),
    /// For every second match, since they can touch.
    other_match_style: Style = Style.default.withFg(.cyan).withUnderline(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether the pattern has to be run again, once.
    pub fn takeChanged(self: *RegexTester) bool;

    /// Up and Down go through the matches, and other keys edit the pattern.
    pub fn handleKey(self: *RegexTester, key: Key) !bool;

    pub fn handleMouse(self: *RegexTester, event: MouseEvent, area: Rect) bool;

    /// Where the terminal cursor belongs.
    pub fn cursorPosition(self: RegexTester, area: Rect) ?geometry.Position;

    pub fn render(self: RegexTester, area: Rect, buf: *Buffer) void;
};

pub const RegexMatch = struct {
    /// Bytes of the text, from and up to.
    start: usize,
    end: usize,
    groups: []const Group = &.{},

    pub const Group = struct {
        /// Its name or its number.
        name: []const u8,
        /// Null when it took no part in the match.
        range: ?[2]usize = null,
    };
};
```
