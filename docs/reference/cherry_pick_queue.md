# CherryPickQueue

`CherryPickQueue`: ordered commits queued to cherry-pick with conflict
indicators and continue, skip, or abort requests.

![CherryPickQueue](../screenshots/cherry_pick_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCherryPickQueue(s: *Stage) !void {
    try s.widget(zui.git.CherryPickQueue{
        .selected = 1,
        .commits = &.{
            .{ .hash = "7f3a91c", .subject = "fix tax rounding on comps", .state = .applied },
            .{ .hash = "2b8d40e", .subject = "backport KDS retry backoff", .state = .conflict, .conflicts = 2 },
            .{ .hash = "5e0c18b", .subject = "guard empty modifier list", .state = .current },
            .{ .hash = "9c1e55a", .subject = "bump receipt schema v4", .state = .queued },
        },
    });
}
```

## Reference

From [`src/widget/cherry_pick_queue.zig`](../../src/widget/cherry_pick_queue.zig).

```zig
pub const CherryPickQueue = struct {
    commits: []const CherryCommit = &.{},
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No cherry-pick in progress",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    applied_success_style: Style = Style.default.withFg(.green),
    conflict_danger_style: Style = Style.default.withFg(.red).withBold(),
    current_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: CherryAction, index: usize };

    /// Pending cherry-pick action, once.
    pub fn takeRequest(self: *CherryPickQueue) ?Request;

    /// `c` continues, `s` skips, `a` aborts, and Enter inspects a commit.
    pub fn handleKey(self: *CherryPickQueue, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *CherryPickQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CherryPickQueue, area: Rect, buf: *Buffer) void;
};

pub const CherryState = enum { applied, conflict, current, queued };

pub const CherryAction = enum { inspect, continue_pick, skip, abort };

pub const CherryCommit = struct {
    hash: []const u8,
    subject: []const u8,
    state: CherryState = .queued,
    conflicts: u16 = 0,
};
```
