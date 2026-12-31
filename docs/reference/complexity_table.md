# ComplexityTable

`ComplexityTable`: functions ranked by cyclomatic and cognitive complexity,
maximum nesting depth, line count, and maintainability risk badge.

![ComplexityTable](../screenshots/complexity_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawComplexityTable(s: *Stage) !void {
    try s.widget(zui.code.ComplexityTable{
        .title = "Complexity Hotspots",
        .selected = 0,
        .functions = &.{
            .{ .name = "reconcileExpediter", .cyclomatic = 21, .cognitive = 34, .max_depth = 6, .lines = 142, .risk = .critical },
            .{ .name = "balanceCourses", .cyclomatic = 13, .cognitive = 18, .max_depth = 4, .lines = 84, .risk = .high },
            .{ .name = "reduceDemiGlace", .cyclomatic = 8, .cognitive = 10, .max_depth = 3, .lines = 51, .risk = .moderate },
            .{ .name = "whiskEmulsion", .cyclomatic = 4, .cognitive = 3, .max_depth = 2, .lines = 26, .risk = .low },
        },
    });
}
```

## Reference

From [`src/widget/complexity_table.zig`](../../src/widget/complexity_table.zig).

```zig
pub const ComplexityTable = struct {
    title: []const u8 = "Complexity Hotspots",
    functions: []const FunctionComplexity = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_depth: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No functions analyzed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_success_style: Style = Style.default.withFg(.green),
    mod_info_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hotspotCount(self: ComplexityTable) usize;

    pub fn takeInspect(self: *ComplexityTable) ?usize;

    pub fn riskBadge(r: ComplexityRisk) []const u8;

    pub fn handleKey(self: *ComplexityTable, key: Key) bool;

    pub fn handleMouse(self: *ComplexityTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ComplexityTable, area: Rect, buf: *Buffer) void;
};

pub const ComplexityRisk = enum {
    low,
    moderate,
    high,
    critical,
};

pub const FunctionComplexity = struct {
    name: []const u8,
    cyclomatic: u16 = 1,
    cognitive: u16 = 0,
    max_depth: u8 = 1,
    lines: u16 = 1,
    risk: ComplexityRisk = .low,
};
```
