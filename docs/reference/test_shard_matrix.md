# TestShardMatrix

`TestShardMatrix`: parallel test-shard balance bars comparing shard wall
times, test counts, mean duration marker, and straggler skew.

![TestShardMatrix](../screenshots/test_shard_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTestShardMatrix(s: *Stage) !void {
    try s.widget(zui.dev.TestShardMatrix{
        .title = "Shards: bistro-ci",
        .skew_warn_pct = 20,
        .shards = &.{
            .{ .shard_id = "shard-1", .wall_ms = 1120, .test_count = 134 },
            .{ .shard_id = "shard-2", .wall_ms = 1790, .test_count = 148 },
            .{ .shard_id = "shard-3", .wall_ms = 1180, .test_count = 131 },
            .{ .shard_id = "shard-4", .wall_ms = 990, .test_count = 119, .failed_count = 1 },
        },
    });
}
```

## Reference

From [`src/widget/test_shard_matrix.zig`](../../src/widget/test_shard_matrix.zig).

```zig
pub const TestShardMatrix = struct {
    title: []const u8 = "Test Shard Balance",
    skew_warn_pct: u8 = 25,
    shards: []const TestShardRow = &.{},
    selected: usize = 0,
    rebalance_requested: ?usize = null,
    show_test_counts: bool = true,
    show_skew_badges: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No parallel test shards",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    balanced_success_style: Style = Style.default.withFg(.green),
    skew_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    stat_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn meanWallMs(self: TestShardMatrix) u64;

    pub fn maxWallMs(self: TestShardMatrix) u32;

    pub fn skewPct(self: TestShardMatrix) u32;

    pub fn takeRebalance(self: *TestShardMatrix) ?usize;

    pub fn handleKey(self: *TestShardMatrix, key: Key) bool;

    pub fn handleMouse(self: *TestShardMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TestShardMatrix, area: Rect, buf: *Buffer) void;
};

pub const TestShardRow = struct {
    shard_id: []const u8,
    wall_ms: u32 = 0,
    test_count: u16 = 0,
    failed_count: u16 = 0,
};
```
