# DoctestRunner

`DoctestRunner`: embedded documentation example runner listing extracted
fenced blocks, execution latency, pass/fail status, and stdout diff preview.

![DoctestRunner](../screenshots/doctest_runner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDoctestRunner(s: *Stage) !void {
    try s.widget(zui.code.DoctestRunner{
        .title = "Doctest Runner",
        .selected = 1,
        .cases = &.{
            .{ .symbol = "sauce.whiskEmulsion", .block_index = 1, .status = .passed, .duration_ms = 14, .expected_out = "61.5C", .actual_out = "61.5C" },
            .{ .symbol = "stock.reduceRatio", .block_index = 2, .status = .failed, .duration_ms = 22, .expected_out = "0.50", .actual_out = "0.48" },
            .{ .symbol = "pastry.foldLayers", .block_index = 1, .status = .passed, .duration_ms = 9, .expected_out = "27 layers", .actual_out = "27 layers" },
        },
    });
}
```

## Reference

From [`src/widget/doctest_runner.zig`](../../src/widget/doctest_runner.zig).

```zig
pub const DoctestRunner = struct {
    title: []const u8 = "Doctest Runner",
    cases: []const DoctestCase = &.{},
    selected: usize = 0,
    rerun_requested: ?usize = null,
    show_output: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No fenced doc examples found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    run_info_style: Style = Style.default.withFg(.cyan).withBold(),
    skip_warning_style: Style = Style.default.withFg(.yellow),
    sym_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn passedCount(self: DoctestRunner) usize;

    pub fn failedCount(self: DoctestRunner) usize;

    pub fn takeRerun(self: *DoctestRunner) ?usize;

    pub fn statusBadge(st: DoctestStatus) []const u8;

    pub fn handleKey(self: *DoctestRunner, key: Key) bool;

    pub fn handleMouse(self: *DoctestRunner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DoctestRunner, area: Rect, buf: *Buffer) void;
};

pub const DoctestStatus = enum {
    passed,
    failed,
    running,
    skipped,
};

pub const DoctestCase = struct {
    symbol: []const u8,
    block_index: u16 = 1,
    status: DoctestStatus = .passed,
    duration_ms: u32 = 0,
    expected_out: []const u8 = "",
    actual_out: []const u8 = "",
};
```
