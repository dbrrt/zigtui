# HunkNavigator

`HunkNavigator`: focused hunk-by-hunk patch stepper with context radius
adjustment, stage/discard/split keys, and progress pill.

![HunkNavigator](../screenshots/hunk_navigator.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHunkNavigator(s: *Stage) !void {
    try s.widget(zui.git.HunkNavigator{
        .file_path = "emulsion.zig",
        .hunk_index = 1,
        .total_hunks = 4,
        .header_range = "@@ -42,5 +42,6 @@",
        .context_lines = 3,
        .lines = &.{
            .{ .kind = .context, .text = "pub fn whiskSauce(yolk_g: f32) f32 {" },
            .{ .kind = .removed, .text = "    const max_c: f32 = 72.0;" },
            .{ .kind = .added, .text = "    const max_c: f32 = 65.5;" },
            .{ .kind = .added, .text = "    const min_c: f32 = 58.0;" },
            .{ .kind = .context, .text = "    return yolk_g * (max_c / 60.0);" },
        },
    });
}
```

## Reference

From [`src/widget/hunk_navigator.zig`](../../src/widget/hunk_navigator.zig).

```zig
pub const HunkNavigator = struct {
    file_path: []const u8 = "patch.diff",
    hunk_index: usize = 0,
    total_hunks: usize = 1,
    header_range: []const u8 = "@@ -1,4 +1,5 @@",
    context_lines: u8 = 3,
    lines: []const HunkDiffLine = &.{},
    selected_line: usize = 0,
    action_requested: ?HunkActionRequest = null,
    show_controls: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No diff hunk selected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    rem_danger_style: Style = Style.default.withFg(.red).withBold(),
    range_info_style: Style = Style.default.withFg(.cyan),
    pill_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeAction(self: *HunkNavigator) ?HunkActionRequest;

    pub fn handleKey(self: *HunkNavigator, key: Key) bool;

    pub fn handleMouse(self: *HunkNavigator, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HunkNavigator, area: Rect, buf: *Buffer) void;
};

pub const HunkDecision = enum {
    stage,
    discard,
    split,
};

pub const HunkLineKind = enum {
    context,
    added,
    removed,
};

pub const HunkDiffLine = struct {
    kind: HunkLineKind = .context,
    text: []const u8,
};

pub const HunkActionRequest = struct {
    hunk_index: usize,
    decision: HunkDecision,
};
```
