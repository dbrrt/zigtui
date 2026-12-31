# MergeQueueView

`MergeQueueView`: speculative CI merge train displaying queued PR batches,
predicted wait time, and bisect-on-failure slot.

![MergeQueueView](../screenshots/merge_queue_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMergeQueueView(s: *Stage) !void {
    try s.widget(zui.git.MergeQueueView{
        .title = "Merge Queue",
        .target_branch = "main",
        .slots = &.{
            .{ .pr_number = 501, .title = "sauce: calibrate brix table", .state = .ready_to_land, .eta_mins = 1, .batch_id = 1 },
            .{ .pr_number = 503, .title = "stock: clarify gelatin raft", .state = .testing, .eta_mins = 4, .batch_id = 1 },
            .{ .pr_number = 504, .title = "pastry: laminate 27 layers", .state = .bisecting, .eta_mins = 11, .batch_id = 2 },
            .{ .pr_number = 507, .title = "menu: add autumn tasting", .state = .queued, .eta_mins = 18, .batch_id = 3 },
        },
    });
}
```

## Reference

From [`src/widget/merge_queue_view.zig`](../../src/widget/merge_queue_view.zig).

```zig
pub const MergeQueueView = struct {
    title: []const u8 = "Merge Queue",
    target_branch: []const u8 = "main",
    slots: []const MergeTrainSlot = &.{},
    selected: usize = 0,
    dequeue_requested: ?usize = null,
    show_eta: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Merge train idle",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    test_info_style: Style = Style.default.withFg(.cyan).withBold(),
    bisect_danger_style: Style = Style.default.withFg(.red).withBold(),
    queue_warning_style: Style = Style.default.withFg(.yellow),
    pr_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn bisectingCount(self: MergeQueueView) usize;

    pub fn takeDequeue(self: *MergeQueueView) ?usize;

    pub fn stateBadge(st: MergeTrainState) []const u8;

    pub fn handleKey(self: *MergeQueueView, key: Key) bool;

    pub fn handleMouse(self: *MergeQueueView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MergeQueueView, area: Rect, buf: *Buffer) void;
};

pub const MergeTrainState = enum {
    ready_to_land,
    testing,
    queued,
    bisecting,
};

pub const MergeTrainSlot = struct {
    pr_number: u32,
    title: []const u8,
    author: []const u8 = "",
    state: MergeTrainState = .queued,
    eta_mins: u16 = 0,
    batch_id: u8 = 1,
};
```
