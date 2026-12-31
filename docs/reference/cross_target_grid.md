# CrossTargetGrid

`CrossTargetGrid`: OS-by-CPU compilation matrix (`linux`/`macos`/`windows`
× `x86_64`/`aarch64`/`riscv64`/`wasm32`) with build status cells.

![CrossTargetGrid](../screenshots/cross_target_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCrossTargetGrid(s: *Stage) !void {
    try s.widget(zui.code.CrossTargetGrid{
        .title = "Targets",
        .targets = &.{
            .{ .os_name = "linux", .cells = .{ .passed, .passed, .passed, .unsupported } },
            .{ .os_name = "macos", .cells = .{ .passed, .passed, .unsupported, .unsupported } },
            .{ .os_name = "windows", .cells = .{ .passed, .failed, .unsupported, .unsupported } },
            .{ .os_name = "wasi", .cells = .{ .unsupported, .unsupported, .unsupported, .building } },
        },
    });
}
```

## Reference

From [`src/widget/cross_target_grid.zig`](../../src/widget/cross_target_grid.zig).

```zig
pub const CrossTargetGrid = struct {
    title: []const u8 = "Cross-Target Matrix",
    arches: [4][]const u8 = .{ "x86_64", "aarch64", "riscv64", "wasm32" },
    targets: []const TargetOsRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    build_requested: ?CrossTargetCell = null,
    show_summary: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cross targets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    build_info_style: Style = Style.default.withFg(.cyan).withBold(),
    unsup_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn passedCount(self: CrossTargetGrid) usize;

    pub fn failedCount(self: CrossTargetGrid) usize;

    pub fn takeBuild(self: *CrossTargetGrid) ?CrossTargetCell;

    pub fn cellGlyph(state: TargetBuildState) []const u8;

    pub fn handleKey(self: *CrossTargetGrid, key: Key) bool;

    pub fn handleMouse(self: *CrossTargetGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CrossTargetGrid, area: Rect, buf: *Buffer) void;
};

pub const TargetBuildState = enum {
    passed,
    failed,
    building,
    unsupported,
};

pub const TargetOsRow = struct {
    os_name: []const u8,
    cells: [4]TargetBuildState = .{ .passed, .passed, .unsupported, .unsupported },
};

pub const CrossTargetCell = struct {
    row: usize,
    col: usize,
};
```
