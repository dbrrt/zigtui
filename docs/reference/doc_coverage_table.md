# DocCoverageTable

`DocCoverageTable`: module-by-module public doc-comment coverage bars
tallying documented items, missing docstrings, and broken doc examples.

![DocCoverageTable](../screenshots/doc_coverage_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDocCoverageTable(s: *Stage) !void {
    try s.widget(zui.code.DocCoverageTable{
        .title = "Doc Coverage",
        .selected = 1,
        .modules = &.{
            .{ .module = "sauce", .documented = 19, .missing = 1, .broken_examples = 0 },
            .{ .module = "stock", .documented = 13, .missing = 7, .broken_examples = 2 },
            .{ .module = "pastry", .documented = 16, .missing = 0, .broken_examples = 0 },
            .{ .module = "garnish", .documented = 9, .missing = 3, .broken_examples = 0 },
        },
    });
}
```

## Reference

From [`src/widget/doc_coverage_table.zig`](../../src/widget/doc_coverage_table.zig).

```zig
pub const DocCoverageTable = struct {
    title: []const u8 = "Doc Coverage",
    modules: []const ModuleDocCoverage = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No public modules scanned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    full_success_style: Style = Style.default.withFg(.green).withBold(),
    partial_warning_style: Style = Style.default.withFg(.yellow),
    broken_danger_style: Style = Style.default.withFg(.red).withBold(),
    mod_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalBroken(self: DocCoverageTable) u32;

    pub fn overallPercent(self: DocCoverageTable) u32;

    pub fn takeInspect(self: *DocCoverageTable) ?usize;

    pub fn handleKey(self: *DocCoverageTable, key: Key) bool;

    pub fn handleMouse(self: *DocCoverageTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DocCoverageTable, area: Rect, buf: *Buffer) void;
};

pub const ModuleDocCoverage = struct {
    module: []const u8,
    documented: u16 = 0,
    missing: u16 = 0,
    broken_examples: u16 = 0,
};
```
