# ReviewerMatrix

`ReviewerMatrix`: reviewers-by-team approval grid tracking requested,
commented, changes-requested, and approved review states.

![ReviewerMatrix](../screenshots/reviewer_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReviewerMatrix(s: *Stage) !void {
    try s.widget(zui.git.ReviewerMatrix{
        .title = "Reviewers",
        .required_approvals = 2,
        .reviewers = &.{
            .{ .handle = "auguste", .team = "sauces", .verdict = .approved, .codeowner = true, .comments = 3 },
            .{ .handle = "marie", .team = "pastry", .verdict = .changes_requested, .codeowner = true, .comments = 5 },
            .{ .handle = "ferran", .team = "lab", .verdict = .commented, .comments = 2 },
            .{ .handle = "rene", .team = "forage", .verdict = .requested, .comments = 0 },
        },
    });
}
```

## Reference

From [`src/widget/reviewer_matrix.zig`](../../src/widget/reviewer_matrix.zig).

```zig
pub const ReviewerMatrix = struct {
    title: []const u8 = "Reviewers",
    required_approvals: u8 = 2,
    reviewers: []const ReviewerRow = &.{},
    selected: usize = 0,
    ping_requested: ?usize = null,
    show_teams: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No reviewers assigned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    approve_success_style: Style = Style.default.withFg(.green).withBold(),
    changes_danger_style: Style = Style.default.withFg(.red).withBold(),
    comment_info_style: Style = Style.default.withFg(.cyan),
    wait_warning_style: Style = Style.default.withFg(.yellow),
    owner_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn approvedCount(self: ReviewerMatrix) usize;

    pub fn changesRequestedCount(self: ReviewerMatrix) usize;

    pub fn isQuorumMet(self: ReviewerMatrix) bool;

    pub fn takePing(self: *ReviewerMatrix) ?usize;

    pub fn verdictTag(v: ReviewVerdictState) []const u8;

    pub fn handleKey(self: *ReviewerMatrix, key: Key) bool;

    pub fn handleMouse(self: *ReviewerMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReviewerMatrix, area: Rect, buf: *Buffer) void;
};

pub const ReviewVerdictState = enum {
    requested,
    commented,
    changes_requested,
    approved,
};

pub const ReviewerRow = struct {
    handle: []const u8,
    team: []const u8 = "",
    verdict: ReviewVerdictState = .requested,
    codeowner: bool = false,
    comments: u16 = 0,
};
```
