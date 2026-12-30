# FuzzDashboard

`FuzzDashboard`: fuzzer campaign table showing executions per second, edge
coverage bars, corpus counts, and unique crash counters.

![FuzzDashboard](../screenshots/fuzz_dashboard.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFuzzDashboard(s: *Stage) !void {
    try s.widget(zui.dev.FuzzDashboard{
        .selected = 1,
        .targets = &.{
            .{ .name = "parse_receipt", .execs_per_sec = 48_200, .coverage_pct = 86.4, .corpus = 940, .crashes = 0 },
            .{ .name = "split_bill", .execs_per_sec = 31_500, .coverage_pct = 74.1, .corpus = 612, .crashes = 2 },
            .{ .name = "qr_payload", .execs_per_sec = 19_800, .coverage_pct = 91.0, .corpus = 1_280, .crashes = 0 },
            .{ .name = "ansi_escape", .execs_per_sec = 0, .coverage_pct = 68.5, .corpus = 430, .crashes = 0, .running = false },
        },
    });
}
```

## Reference

From [`src/widget/fuzz_dashboard.zig`](../../src/widget/fuzz_dashboard.zig).

```zig
pub const FuzzDashboard = struct {
    targets: []const FuzzTarget = &.{},
    show_header: bool = true,
    show_corpus: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    toggle_requested: ?usize = null,
    empty_text: []const u8 = "No fuzz targets",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cov_accent_style: Style = Style.default.withFg(.cyan),
    clean_success_style: Style = Style.default.withFg(.green),
    crash_danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Target index whose run/pause toggle was requested with Space/Enter, once.
    pub fn takeToggle(self: *FuzzDashboard) ?usize;

    /// Space/Enter requests pause or resume for the selected fuzz target.
    pub fn handleKey(self: *FuzzDashboard, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *FuzzDashboard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FuzzDashboard, area: Rect, buf: *Buffer) void;
};

pub const FuzzTarget = struct {
    name: []const u8,
    execs_per_sec: u64 = 0,
    coverage_pct: f64 = 0,
    corpus: u32 = 0,
    crashes: u32 = 0,
    running: bool = true,
};
```
