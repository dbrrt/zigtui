# BackfillProgress

`BackfillProgress`: historical partition backfill tracker with date-chunk
completion bar, done/total partitions, worker concurrency, and ETA readout.

![BackfillProgress](../screenshots/backfill_progress.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBackfillProgress(s: *Stage) !void {
    try s.widget(zui.db.BackfillProgress{
        .title = "Backfills: dbt-bistro",
        .backfills = &.{
            .{ .target_model = "fct_dish_margins", .date_window = "2025-H2", .done_chunks = 148, .total_chunks = 180, .workers = 12, .eta_label = "8m" },
            .{ .target_model = "fct_wine_pairings", .date_window = "2026-Q1", .done_chunks = 62, .total_chunks = 90, .workers = 6, .eta_label = "err", .failed_chunks = 2 },
            .{ .target_model = "dim_seasonal_menus", .date_window = "2024", .done_chunks = 52, .total_chunks = 52, .workers = 4, .eta_label = "done" },
        },
    });
}
```

## Reference

From [`src/widget/backfill_progress.zig`](../../src/widget/backfill_progress.zig).

```zig
pub const BackfillProgress = struct {
    title: []const u8 = "Historical Backfills",
    backfills: []const BackfillJobRow = &.{},
    selected: usize = 0,
    pause_requested: ?usize = null,
    show_workers: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No partition backfills in flight",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalFailedChunks(self: BackfillProgress) u32;

    pub fn takePause(self: *BackfillProgress) ?usize;

    pub fn handleKey(self: *BackfillProgress, key: Key) bool;

    pub fn handleMouse(self: *BackfillProgress, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BackfillProgress, area: Rect, buf: *Buffer) void;
};

pub const BackfillJobRow = struct {
    target_model: []const u8,
    date_window: []const u8 = "2025-Q4",
    done_chunks: u16 = 45,
    total_chunks: u16 = 90,
    workers: u8 = 8,
    eta_label: []const u8 = "14m",
    failed_chunks: u16 = 0,
};
```
