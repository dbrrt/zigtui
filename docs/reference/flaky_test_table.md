# FlakyTestTable

`FlakyTestTable`: intermittent test tracker displaying pass/fail history
squares, flake rate `%`, quarantine flag, and last failure reason.

![FlakyTestTable](../screenshots/flaky_test_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFlakyTestTable(s: *Stage) !void {
    try s.widget(zui.dev.FlakyTestTable{
        .suite_name = "Flaky Suite: bistro-ci",
        .tests = &.{
            .{ .test_name = "oven_timer_race", .history_mask = 0b10110101, .flake_pct = 38, .quarantined = true, .last_error = "ETIMEDOUT" },
            .{ .test_name = "pos_sync_retry", .history_mask = 0b11101101, .flake_pct = 25, .quarantined = false, .last_error = "ECONNRESET" },
            .{ .test_name = "broth_pid_settle", .history_mask = 0b11110111, .flake_pct = 12, .quarantined = false, .last_error = "overshoot" },
            .{ .test_name = "printer_cut_ack", .history_mask = 0b01111101, .flake_pct = 25, .quarantined = true, .last_error = "EAGAIN" },
        },
    });
}
```

## Reference

From [`src/widget/flaky_test_table.zig`](../../src/widget/flaky_test_table.zig).

```zig
pub const FlakyTestTable = struct {
    suite_name: []const u8 = "Flaky Test Tracker",
    tests: []const FlakyTestRow = &.{},
    selected: usize = 0,
    quarantine_toggled: ?usize = null,
    show_errors: bool = true,
    show_history: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No intermittent tests detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    quarantine_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rate_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn quarantinedCount(self: FlakyTestTable) usize;

    pub fn takeQuarantineToggle(self: *FlakyTestTable) ?usize;

    pub fn handleKey(self: *FlakyTestTable, key: Key) bool;

    pub fn handleMouse(self: *FlakyTestTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FlakyTestTable, area: Rect, buf: *Buffer) void;
};

pub const FlakyTestRow = struct {
    test_name: []const u8,
    history_mask: u8 = 0b11011011,
    flake_pct: u8 = 0,
    quarantined: bool = false,
    last_error: []const u8 = "",
};
```
