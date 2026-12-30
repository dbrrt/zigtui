# BisectLog

`BisectLog`: `git bisect` session steps with remaining commit estimate,
verdict badges (`good`, `bad`, `skip`, `test`), and action requests.

![BisectLog](../screenshots/bisect_log.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBisectLog(s: *Stage) !void {
    try s.widget(zui.git.BisectLog{
        .remaining_commits = 11,
        .selected = 3,
        .steps = &.{
            .{ .hash = "c81e728", .verdict = .bad, .subject = "async thermal receipt flush", .author = "ken" },
            .{ .hash = "e4da3b7", .verdict = .good, .subject = "tag v2.3 dinner service", .author = "mio" },
            .{ .hash = "1679091", .verdict = .skip, .subject = "wip schema fixture", .author = "ken" },
            .{ .hash = "8f14e45", .verdict = .current, .subject = "batch line-item taxes", .author = "ren" },
        },
    });
}
```

## Reference

From [`src/widget/bisect_log.zig`](../../src/widget/bisect_log.zig).

```zig
pub const BisectLog = struct {
    steps: []const BisectStep = &.{},
    remaining_commits: u32 = 0,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No bisect session",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    good_success_style: Style = Style.default.withFg(.green),
    bad_danger_style: Style = Style.default.withFg(.red).withBold(),
    skip_warning_style: Style = Style.default.withFg(.yellow),
    current_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: BisectAction, index: usize };

    /// Pending bisect action (`good`, `bad`, `skip`, `reset`, `inspect`), once.
    pub fn takeRequest(self: *BisectLog) ?Request;

    /// Approximate binary-search steps remaining for `remaining_commits`.
    pub fn estimatedSteps(self: BisectLog) u8;

    /// `g`, `b`, `s`, `R` and Enter request bisect actions on the selected step.
    pub fn handleKey(self: *BisectLog, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *BisectLog, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BisectLog, area: Rect, buf: *Buffer) void;
};

pub const BisectVerdict = enum { good, bad, skip, current };

pub const BisectAction = enum { good, bad, skip, reset, inspect };

pub const BisectStep = struct {
    hash: []const u8,
    verdict: BisectVerdict = .good,
    subject: []const u8 = "",
    author: []const u8 = "",
};
```
