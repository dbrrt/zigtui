# CheckRuns

`CheckRuns`: the checks of a commit, those that need a look first, with a
summary on top.

![CheckRuns](../screenshots/check_runs.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCheckRuns(s: *Stage) !void {
    try s.widget(zui.git.CheckRuns{
        .checks = &.{
            .{ .name = "build (linux)", .state = .passed, .elapsed_ms = 74_000, .required = true },
            .{ .name = "build (macos)", .state = .running, .elapsed_ms = 41_000 },
            .{ .name = "tests", .state = .failed, .note = "2 of 814 failed", .elapsed_ms = 133_000, .required = true },
            .{ .name = "lint", .state = .passed, .elapsed_ms = 9_000 },
            .{ .name = "deploy preview", .state = .queued },
            .{ .name = "benchmarks", .state = .skipped, .note = "only on main" },
        },
    });
}
```

## Reference

From [`src/widget/check_runs.zig`](../../src/widget/check_runs.zig).

```zig
pub const CheckRuns = struct {
    checks: []const CheckRun = &.{},
    /// Counted in the order on screen, see `checkAt`.
    selected: usize = 0,
    offset: usize = 0,
    /// Index into `checks`.
    opened: ?usize = null,
    show_summary: bool = true,
    focused: bool = true,
    style: Style = .{},
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    passed_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The check whose log to show, once.
    pub fn takeOpened(self: *CheckRuns) ?usize;

    pub fn count(self: CheckRuns, state: CheckRun.State) usize;

    /// The index in `checks` of a row.
    pub fn checkAt(self: CheckRuns, row: usize) ?usize;

    /// The arrow and paging keys move, and Enter opens a check.
    pub fn handleKey(self: *CheckRuns, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *CheckRuns, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CheckRuns, area: Rect, buf: *Buffer) void;
};

pub const CheckRun = struct {
    name: []const u8,
    state: State = .queued,
    /// What it says, such as the number of failed tests.
    note: []const u8 = "",
    elapsed_ms: ?u64 = null,
    required: bool = false,

    /// In the order they are shown.
    pub const State = enum {
        failed,
        running,
        queued,
        passed,
        skipped,
    };
};
```
