# FixtureInspector

`FixtureInspector`: test fixture setup/teardown dependency tree with
per-fixture wall duration and ephemeral temp-dir path preview.

![FixtureInspector](../screenshots/fixture_inspector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFixtureInspector(s: *Stage) !void {
    try s.widget(zui.dev.FixtureInspector{
        .suite_title = "Fixtures: kitchen_e2e",
        .fixtures = &.{
            .{ .name = "pg_pantry", .depth = 0, .duration_ms = 118, .temp_path = "/tmp/pantry1", .state = .ready },
            .{ .name = "seed_recipes", .depth = 1, .duration_ms = 36, .temp_path = "/tmp/menu2", .state = .ready },
            .{ .name = "oven_mock", .depth = 1, .duration_ms = 49, .temp_path = "/tmp/oven3", .state = .setup_running },
            .{ .name = "pos_spool", .depth = 2, .duration_ms = 82, .temp_path = "/tmp/spool4", .state = .teardown_failed },
        },
    });
}
```

## Reference

From [`src/widget/fixture_inspector.zig`](../../src/widget/fixture_inspector.zig).

```zig
pub const FixtureInspector = struct {
    suite_title: []const u8 = "Fixture Dependency Tree",
    fixtures: []const FixtureNodeRow = &.{},
    selected: usize = 0,
    open_dir_requested: ?usize = null,
    show_temp_paths: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No test fixtures registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    running_info_style: Style = Style.default.withFg(.cyan),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    clean_muted_style: Style = Style.default.withDim(),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(s: FixtureLifecycle) []const u8;

    pub fn totalSetupMs(self: FixtureInspector) u64;

    pub fn takeOpenDir(self: *FixtureInspector) ?usize;

    pub fn handleKey(self: *FixtureInspector, key: Key) bool;

    pub fn handleMouse(self: *FixtureInspector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FixtureInspector, area: Rect, buf: *Buffer) void;
};

pub const FixtureLifecycle = enum {
    ready,
    setup_running,
    teardown_failed,
    cleaned,
};

pub const FixtureNodeRow = struct {
    name: []const u8,
    depth: u8 = 0,
    duration_ms: u32 = 0,
    temp_path: []const u8 = "",
    state: FixtureLifecycle = .ready,
};
```
