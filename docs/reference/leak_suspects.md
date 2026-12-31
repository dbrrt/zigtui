# LeakSuspects

`LeakSuspects`: monotonically growing allocation sites table with retention
ratio, sample backtrace frame, and 4-bucket allocation age histogram.

![LeakSuspects](../screenshots/leak_suspects.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLeakSuspects(s: *Stage) !void {
    try s.widget(zui.dev.LeakSuspects{
        .title = "Leak Suspects: bistro",
        .suspects = &.{
            .{ .site_label = "TicketNote.dupe", .backtrace_top = "parseNote", .live_kb = 1840, .retention_pct = 94, .age_buckets = .{ 1, 2, 3, 4 } },
            .{ .site_label = "SauceAst.clone", .backtrace_top = "evalStep", .live_kb = 920, .retention_pct = 82, .age_buckets = .{ 1, 3, 4, 4 } },
            .{ .site_label = "MenuPng.decode", .backtrace_top = "warmThumb", .live_kb = 540, .retention_pct = 56, .age_buckets = .{ 2, 3, 2, 1 } },
            .{ .site_label = "SessionMap.put", .backtrace_top = "openTab", .live_kb = 210, .retention_pct = 31, .age_buckets = .{ 3, 2, 1, 0 } },
        },
    });
}
```

## Reference

From [`src/widget/leak_suspects.zig`](../../src/widget/leak_suspects.zig).

```zig
pub const LeakSuspects = struct {
    title: []const u8 = "Leak Suspects",
    suspects: []const LeakSuspectRow = &.{},
    selected: usize = 0,
    trace_requested: ?usize = null,
    show_age_hist: bool = true,
    show_backtrace: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No growing allocation sites",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    leak_danger_style: Style = Style.default.withFg(.red).withBold(),
    watch_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    trace_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalRetainedKb(self: LeakSuspects) u64;

    pub fn takeTrace(self: *LeakSuspects) ?usize;

    pub fn handleKey(self: *LeakSuspects, key: Key) bool;

    pub fn handleMouse(self: *LeakSuspects, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LeakSuspects, area: Rect, buf: *Buffer) void;
};

pub const LeakSuspectRow = struct {
    site_label: []const u8,
    backtrace_top: []const u8 = "",
    live_kb: u32 = 0,
    retention_pct: u8 = 0,
    age_buckets: [4]u8 = .{ 1, 2, 3, 4 },
};
```
