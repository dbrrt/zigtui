# TestExplorer

`TestExplorer`: suites of tests with how each went, and the message of the
selected failure below.

![TestExplorer](../screenshots/test_explorer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTestExplorer(s: *Stage) !void {
    const folded = try s.once([_]bool{ false, true, false });
    try s.widget(zui.dev.TestExplorer{
        .selected = 3,
        .folded = folded,
        .suites = &.{
            .{ .name = "orders", .items = &.{
                .{ .name = "an order needs a table", .state = .passed, .elapsed_ms = 4 },
                .{ .name = "soup is served first", .state = .passed, .elapsed_ms = 11 },
                .{ .name = "a table is served once", .state = .failed, .elapsed_ms = 230, .message = "expected 1 serving, found 2 at orders.zig:88" },
            } },
            .{ .name = "menu", .items = &.{ .{ .name = "prices", .state = .passed }, .{ .name = "seasons", .state = .skipped } } },
            .{ .name = "kitchen", .items = &.{ .{ .name = "all burners at once", .state = .running, .elapsed_ms = 2400 }, .{ .name = "night shift" } } },
        },
    });
}
```

## Reference

From [`src/widget/test_explorer.zig`](../../src/widget/test_explorer.zig).

```zig
pub const TestExplorer = struct {
    suites: []const TestSuite = &.{},
    /// Which suites are folded, in memory of the caller.
    folded: []bool = &.{},
    /// Counted in rows, with a heading for each suite.
    selected: usize = 0,
    offset: usize = 0,
    /// The suite, and the test unless all of it is meant.
    run: ?rows.Place = null,
    focused: bool = true,
    style: Style = .{},
    suite_style: Style = Style.default.withBold(),
    passed_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// What to run, once.
    pub fn takeRun(self: *TestExplorer) ?rows.Place;

    /// Enter runs a test or a suite, Left and Right fold, and `n` goes to the
    /// next failure.
    pub fn handleKey(self: *TestExplorer, key: Key, area: Rect) bool;

    /// A click selects, or folds on a suite, and a double click runs a test.
    pub fn handleMouse(self: *TestExplorer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TestExplorer, area: Rect, buf: *Buffer) void;
};

pub const TestCase = struct {
    name: []const u8,
    state: State = .waiting,
    elapsed_ms: ?u64 = null,
    message: []const u8 = "",

    pub const State = enum {
        waiting,
        running,
        passed,
        failed,
        skipped,
    };
};

pub const TestSuite = struct { name: []const u8, items: []const TestCase = &.{} };
```
