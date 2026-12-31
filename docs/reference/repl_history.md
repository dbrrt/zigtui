# ReplHistory

`ReplHistory`: interactive evaluation history pairing numbered input
expressions with pretty-printed return values, errors, and inferred types.

![ReplHistory](../screenshots/repl_history.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReplHistory(s: *Stage) !void {
    try s.widget(zui.code.ReplHistory{
        .title = "REPL History",
        .selected = 1,
        .entries = &.{
            .{ .seq = 1, .expr = "brix(1200, 540)", .result = "14.8", .type_name = "f32" },
            .{ .seq = 2, .expr = "whisk(74.0)", .result = "error.BrokenSauce", .type_name = "!Emulsion", .is_error = true },
            .{ .seq = 3, .expr = "Course.dessert", .result = ".dessert", .type_name = "Course" },
            .{ .seq = 4, .expr = "foldLayers(3)", .result = "27", .type_name = "u16" },
        },
    });
}
```

## Reference

From [`src/widget/repl_history.zig`](../../src/widget/repl_history.zig).

```zig
pub const ReplHistory = struct {
    title: []const u8 = "REPL History",
    entries: []const ReplEvalEntry = &.{},
    selected: usize = 0,
    recall_requested: ?usize = null,
    show_types: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No evaluated expressions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    prompt_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    val_success_style: Style = Style.default.withFg(.green).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn errorCount(self: ReplHistory) usize;

    pub fn takeRecall(self: *ReplHistory) ?usize;

    pub fn handleKey(self: *ReplHistory, key: Key) bool;

    pub fn handleMouse(self: *ReplHistory, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReplHistory, area: Rect, buf: *Buffer) void;
};

pub const ReplEvalEntry = struct {
    seq: u32 = 1,
    expr: []const u8,
    result: []const u8 = "",
    type_name: []const u8 = "",
    is_error: bool = false,
};
```
