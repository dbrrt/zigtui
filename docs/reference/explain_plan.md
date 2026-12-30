# ExplainPlan

`ExplainPlan`: the steps of a database query, with where the time went and
where the estimate of the rows was far off.

![ExplainPlan](../screenshots/explain_plan.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawExplainPlan(s: *Stage) !void {
    try s.widget(zui.db.ExplainPlan{
        .selected = 3,
        .nodes = &.{
            .{ .name = "Limit", .target = "10", .ms = 0.1, .rows = 10, .estimate = 10 },
            .{ .name = "Sort", .target = "placed_at desc", .depth = 1, .ms = 46, .rows = 8400, .estimate = 9100 },
            .{ .name = "Hash Join", .target = "table_id = id", .depth = 2, .ms = 31, .rows = 8400, .estimate = 9100 },
            .{ .name = "Seq Scan", .target = "orders", .depth = 3, .ms = 412, .rows = 8400, .estimate = 70 },
            .{ .name = "Hash", .depth = 3, .ms = 2, .rows = 24, .estimate = 24 },
            .{ .name = "Index Scan", .target = "tables_pkey", .depth = 4, .ms = 1, .rows = 24, .estimate = 24 },
        },
    });
}
```

## Reference

From [`src/widget/explain_plan.zig`](../../src/widget/explain_plan.zig).

```zig
pub const ExplainPlan = struct {
    nodes: []const PlanNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The estimate is marked when it is wrong by this factor.
    warn_factor: f64 = 10,
    focused: bool = true,
    style: Style = .{},
    target_style: Style = Style.default.withFg(.cyan),
    slow_style: Style = Style.default.withFg(.red),
    bar_style: Style = Style.default.withFg(.blue),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *ExplainPlan, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *ExplainPlan, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ExplainPlan, area: Rect, buf: *Buffer) void;
};

pub const PlanNode = struct {
    name: []const u8,
    /// The table or index, or the condition.
    target: []const u8 = "",
    depth: u16 = 0,
    /// Time in this step alone.
    ms: f64 = 0,
    rows: f64 = 0,
    estimate: ?f64 = null,

    /// How many times too low or too high the estimate was, 1 when it is right.
    pub fn missedBy(self: PlanNode) f64;
};
```
