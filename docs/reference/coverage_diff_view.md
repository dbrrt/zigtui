# CoverageDiffView

`CoverageDiffView`: PR patch-coverage gutter view highlighting newly added
executable lines that lack test hits against a patch coverage target.

![CoverageDiffView](../screenshots/coverage_diff_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCoverageDiffView(s: *Stage) !void {
    try s.widget(zui.dev.CoverageDiffView{
        .file_path = "src/sauce_pid.zig",
        .target_pct = 80,
        .lines = &.{
            .{ .line_no = 41, .code = "pub fn stepBrix(x: u16) u16 {", .status = .context },
            .{ .line_no = 42, .code = "  if (x > 92) return 92;", .hits = 0, .status = .uncovered_added },
            .{ .line_no = 43, .code = "  // simmer reduction guard", .status = .non_exec_added },
            .{ .line_no = 44, .code = "  return x + 1;", .hits = 18, .status = .covered_added },
        },
    });
}
```

## Reference

From [`src/widget/coverage_diff_view.zig`](../../src/widget/coverage_diff_view.zig).

```zig
pub const CoverageDiffView = struct {
    file_path: []const u8 = "src/module.zig",
    target_pct: u8 = 80,
    lines: []const CoveragePatchLine = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_hit_counts: bool = true,
    show_line_numbers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No patch lines in diff",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    covered_success_style: Style = Style.default.withFg(.green).withBold(),
    missed_danger_style: Style = Style.default.withFg(.red).withBold(),
    nonexec_muted_style: Style = Style.default.withDim(),
    target_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn uncoveredCount(self: CoverageDiffView) usize;

    pub fn patchCoveragePct(self: CoverageDiffView) u8;

    pub fn takeJump(self: *CoverageDiffView) ?usize;

    pub fn handleKey(self: *CoverageDiffView, key: Key) bool;

    pub fn handleMouse(self: *CoverageDiffView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CoverageDiffView, area: Rect, buf: *Buffer) void;
};

pub const PatchLineCoverage = enum {
    covered_added,
    uncovered_added,
    non_exec_added,
    context,
};

pub const CoveragePatchLine = struct {
    line_no: u32,
    code: []const u8,
    hits: u32 = 0,
    status: PatchLineCoverage = .context,
};
```
