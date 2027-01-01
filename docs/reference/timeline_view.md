# TimelineView

`TimelineView`: VS Code-style Explorer "TIMELINE" pane displaying
chronological git commits, local file saves, and milestones for the
active file with diff, open, and restore requests.

![TimelineView](../screenshots/timeline_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTimelineView(s: *Stage) !void {
    try s.widget(zui.code.TimelineView{
        .file_name = "code_editor.zig",
        .events = &.{
            .{ .label = "File Saved", .when = "2m ago", .detail = "local", .source = .local_save },
            .{ .label = "feat: add multi-cursor", .when = "1h ago", .detail = "a3f9c12", .source = .git_commit },
            .{ .label = "fix: clamp viewport scroll", .when = "yesterday", .detail = "8d12e4b", .source = .git_commit },
            .{ .label = "v1.0.0", .when = "3d ago", .detail = "release", .source = .tag },
        },
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/timeline_view.zig`](../../src/widget/timeline_view.zig).

```zig
/// Chronological file history & local save timeline pane.
pub const TimelineView = struct {
    /// Active file name displayed in the header.
    file_name: []const u8 = "",
    events: []const TimelineEvent = &.{},
    filter: TimelineFilter = .all,
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No timeline entries",
    focused: bool = true,
    pending: ?TimelineRequest = null,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    accent_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last timeline action request, once.
    pub fn takeRequest(self: *TimelineView) ?TimelineRequest;

    /// Number of events visible under the active source filter.
    pub fn visibleCount(self: TimelineView) usize;

    /// Original index in `events` for visible row `vis_row`.
    pub fn eventIndexAt(self: TimelineView, vis_row: usize) ?usize;

    pub fn handleKey(self: *TimelineView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *TimelineView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TimelineView, area: Rect, buf: *Buffer) void;
};

/// Origin of a timeline event.
pub const TimelineSource = enum {
    git_commit,
    local_save,
    tag,
    test_run,
};

/// One chronological entry for the active file.
pub const TimelineEvent = struct {
    /// Summary message or save label (e.g. `"fix: clamp viewport"` or `"File Saved"`).
    label: []const u8,
    /// Relative timestamp (e.g. `"2m ago"`, `"yesterday"`).
    when: []const u8 = "",
    /// Short author name, commit hash, or detail.
    detail: []const u8 = "",
    source: TimelineSource = .git_commit,
};

/// Source filter for `TimelineView`.
pub const TimelineFilter = enum {
    all,
    git_only,
    local_only,
};

/// User intent emitted by `TimelineView`.
pub const TimelineAction = enum {
    diff,
    open,
    restore,
};

/// Action paired with the target index in `events`.
pub const TimelineRequest = struct {
    action: TimelineAction,
    index: usize,
};
```
