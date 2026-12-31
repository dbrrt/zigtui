# PipelineRunGrid

`PipelineRunGrid`: scheduled ETL/dbt DAG runs-by-date matrix coloring
success (`[✓]`), retry (`[~]`), SLA miss (`[▲]`), and failed (`[✕]`) cells.

![PipelineRunGrid](../screenshots/pipeline_run_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPipelineRunGrid(s: *Stage) !void {
    try s.widget(zui.db.PipelineRunGrid{
        .orchestrator_title = "ETL Run Grid: dbt-bistro",
        .dags = &.{
            .{ .dag_name = "mart_daily_covers", .schedule_tag = "@daily", .last_duration = "3m40s", .runs = &.{ .succeeded, .succeeded, .sla_missed, .succeeded } },
            .{ .dag_name = "stg_pos_receipts", .schedule_tag = "@15m", .last_duration = "0m52s", .runs = &.{ .succeeded, .retried_ok, .succeeded, .failed } },
            .{ .dag_name = "int_ingredient_cost", .schedule_tag = "@hourly", .last_duration = "1m18s", .runs = &.{ .succeeded, .succeeded, .succeeded, .running } },
        },
    });
}
```

## Reference

From [`src/widget/pipeline_run_grid.zig`](../../src/widget/pipeline_run_grid.zig).

```zig
pub const PipelineRunGrid = struct {
    orchestrator_title: []const u8 = "ETL Run Grid: dbt-bistro",
    dags: []const PipelineDagRow = &.{},
    selected: usize = 0,
    rerun_requested: ?usize = null,
    show_schedules: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No scheduled ETL pipelines found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    run_info_style: Style = Style.default.withFg(.cyan).withBold(),
    sla_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failingDagCount(self: PipelineRunGrid) usize;

    pub fn takeRerun(self: *PipelineRunGrid) ?usize;

    pub fn handleKey(self: *PipelineRunGrid, key: Key) bool;

    pub fn handleMouse(self: *PipelineRunGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PipelineRunGrid, area: Rect, buf: *Buffer) void;
};

pub const DagRunCellState = enum {
    succeeded,
    retried_ok,
    sla_missed,
    failed,
    running,
};

pub const PipelineDagRow = struct {
    dag_name: []const u8,
    schedule_tag: []const u8 = "@hourly",
    last_duration: []const u8 = "4m12s",
    runs: []const DagRunCellState = &.{},
};
```
