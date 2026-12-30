# PullRequestList

`PullRequestList`: filterable pull request inbox with review state, draft
indicator, diff stat, and age.

![PullRequestList](../screenshots/pull_request_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPullRequestList(s: *Stage) !void {
    try s.widget(zui.git.PullRequestList{
        .selected = 0,
        .items = &.{
            .{ .number = 214, .title = "broth timer alerts", .author = "ken", .review = .approved, .added = 64, .removed = 11, .age_ms = 7_200_000 },
            .{ .number = 218, .title = "split-check rounding", .author = "mio", .review = .changes_requested, .added = 38, .removed = 19, .age_ms = 18_000_000 },
            .{ .number = 221, .title = "patio table layout", .author = "ren", .review = .pending, .added = 92, .removed = 8, .age_ms = 3_600_000 },
            .{ .number = 223, .title = "wip tasting menu export", .author = "yuki", .review = .draft, .added = 25, .removed = 3, .age_ms = 1_200_000 },
        },
    });
}
```

## Reference

From [`src/widget/pull_request_list.zig`](../../src/widget/pull_request_list.zig).

```zig
pub const PullRequestList = struct {
    items: []const PullRequest = &.{},
    filter: PrFilter = .all,
    show_diff_stat: bool = true,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No pull requests",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    approved_success_style: Style = Style.default.withFg(.green),
    changes_danger_style: Style = Style.default.withFg(.red).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Underlying `items` index chosen with Enter or double-click, once.
    pub fn takePicked(self: *PullRequestList) ?usize;

    /// `f`/Tab cycles review filter; Enter picks the selected pull request.
    pub fn handleKey(self: *PullRequestList, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *PullRequestList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PullRequestList, area: Rect, buf: *Buffer) void;
};

pub const PrReviewState = enum { approved, changes_requested, pending, draft };

pub const PrFilter = enum {
    all,
    ready,
    approved,
    draft,

    pub fn next(self: PrFilter) PrFilter;

    pub fn matches(self: PrFilter, state: PrReviewState) bool;
};

pub const PullRequest = struct {
    number: u32,
    title: []const u8,
    author: []const u8 = "",
    review: PrReviewState = .pending,
    added: u32 = 0,
    removed: u32 = 0,
    age_ms: u64 = 0,
};
```
