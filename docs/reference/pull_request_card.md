# PullRequestCard

`PullRequestCard`: pull-request header card displaying state, branch target,
diff stats, CI check rollup, reviewer verdicts, and merge readiness.

![PullRequestCard](../screenshots/pull_request_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPullRequestCard(s: *Stage) !void {
    try s.widget(zui.git.PullRequestCard{
        .number = 214,
        .title = "split counter bill by seat",
        .author = "mio",
        .source_branch = "feat/seat-split",
        .target_branch = "main",
        .additions = 148,
        .deletions = 32,
        .checks_passed = 6,
        .checks_failed = 0,
        .checks_pending = 0,
        .reviewers = &.{
            .{ .handle = "ken", .verdict = .approved },
            .{ .handle = "ren", .verdict = .commented },
        },
    });
}
```

## Reference

From [`src/widget/pull_request_card.zig`](../../src/widget/pull_request_card.zig).

```zig
pub const PullRequestCard = struct {
    number: u32 = 0,
    title: []const u8 = "",
    author: []const u8 = "",
    source_branch: []const u8 = "HEAD",
    target_branch: []const u8 = "main",
    state: PrCardState = .open,
    additions: u32 = 0,
    deletions: u32 = 0,
    checks_passed: u16 = 0,
    checks_failed: u16 = 0,
    checks_pending: u16 = 0,
    conflicts: bool = false,
    reviewers: []const PrReviewer = &.{},
    action: ?PrCardAction = null,
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    branch_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Action triggered with `m`/Enter (merge) or `r` (rerun checks), once.
    pub fn takeAction(self: *PullRequestCard) ?PrCardAction;

    pub fn isMergeReady(self: PullRequestCard) bool;

    pub fn handleKey(self: *PullRequestCard, key: Key) bool;

    pub fn handleMouse(self: *PullRequestCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PullRequestCard, area: Rect, buf: *Buffer) void;
};

pub const PrCardState = enum { open, draft, merged, closed };

pub const ReviewerVerdict = enum { approved, changes_requested, commented, pending };

pub const PrReviewer = struct {
    handle: []const u8,
    verdict: ReviewerVerdict = .pending,
};

pub const PrCardAction = enum { merge, rerun_checks };
```
