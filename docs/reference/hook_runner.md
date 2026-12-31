# HookRunner

`HookRunner`: pre-commit and pre-push Git hook execution list showing
per-hook runtime, modified-files warning, and skip key.

![HookRunner](../screenshots/hook_runner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHookRunner(s: *Stage) !void {
    try s.widget(zui.git.HookRunner{
        .stage = .pre_commit,
        .hooks = &.{
            .{ .name = "zig-fmt", .state = .passed, .runtime_ms = 64, .modified_files = 2 },
            .{ .name = "recipe-lint", .state = .failed, .runtime_ms = 142 },
            .{ .name = "secret-scan", .state = .passed, .runtime_ms = 38 },
            .{ .name = "allergen-audit", .state = .running, .runtime_ms = 95 },
        },
    });
}
```

## Reference

From [`src/widget/hook_runner.zig`](../../src/widget/hook_runner.zig).

```zig
pub const HookRunner = struct {
    stage: HookStage = .pre_commit,
    hooks: []const HookEntry = &.{},
    selected: usize = 0,
    rerun_requested: ?usize = null,
    skip_requested: ?usize = null,
    show_timings: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Git hooks configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    run_info_style: Style = Style.default.withFg(.cyan),
    skip_muted_style: Style = Style.default.withDim(),
    hint_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stageLabel(s: HookStage) []const u8;

    pub fn statePrefix(st: HookRunState) []const u8;

    pub fn failedCount(self: HookRunner) usize;

    pub fn totalRuntimeMs(self: HookRunner) u64;

    pub fn takeRerun(self: *HookRunner) ?usize;

    pub fn takeSkip(self: *HookRunner) ?usize;

    pub fn handleKey(self: *HookRunner, key: Key) bool;

    pub fn handleMouse(self: *HookRunner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HookRunner, area: Rect, buf: *Buffer) void;
};

pub const HookStage = enum {
    pre_commit,
    commit_msg,
    pre_push,
};

pub const HookRunState = enum {
    passed,
    failed,
    running,
    skipped,
};

pub const HookEntry = struct {
    name: []const u8,
    state: HookRunState = .passed,
    runtime_ms: u32 = 0,
    modified_files: u16 = 0,
};
```
