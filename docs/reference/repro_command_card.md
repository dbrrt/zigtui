# ReproCommandCard

`ReproCommandCard`: copyable minimal reproduction card packaging PRNG seed,
environment variables, target test filter, and exact CLI invocation.

![ReproCommandCard](../screenshots/repro_command_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReproCommandCard(s: *Stage) !void {
    try s.widget(zui.dev.ReproCommandCard{
        .failure_title = "Repro: prop_brine_ratio",
        .seed = 0xcafe9e37,
        .target_filter = "sauce.test.prop_brine_ratio",
        .cli_command = "zig build test -- --seed=0xcafe9e37",
        .env_vars = &.{
            .{ .key = "BISTRO_OVEN", .value = "strict" },
            .{ .key = "TZ", .value = "UTC" },
        },
    });
}
```

## Reference

From [`src/widget/repro_command_card.zig`](../../src/widget/repro_command_card.zig).

```zig
pub const ReproCommandCard = struct {
    failure_title: []const u8 = "Minimal Reproduction",
    seed: u64 = 0x5eedcafe,
    target_filter: []const u8 = "test.prop_invariant",
    cli_command: []const u8 = "zig build test -- --seed=0x5eedcafe",
    env_vars: []const ReproEnvPair = &.{},
    selected: usize = 0,
    copy_requested: bool = false,
    run_requested: bool = false,
    show_env_vars: bool = true,
    show_seed_row: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cmd_success_style: Style = Style.default.withFg(.green).withBold(),
    seed_info_style: Style = Style.default.withFg(.cyan),
    env_warning_style: Style = Style.default.withFg(.yellow),
    hint_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn visibleRowCount(self: ReproCommandCard) usize;

    pub fn takeCopy(self: *ReproCommandCard) bool;

    pub fn takeRun(self: *ReproCommandCard) bool;

    pub fn handleKey(self: *ReproCommandCard, key: Key) bool;

    pub fn handleMouse(self: *ReproCommandCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReproCommandCard, area: Rect, buf: *Buffer) void;
};

pub const ReproEnvPair = struct {
    key: []const u8,
    value: []const u8,
};
```
