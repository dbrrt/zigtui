# BackportMatrix

`BackportMatrix`: maintenance release-branches grid (`v1.2`, `v1.3`, `v1.4`)
tracking cherry-pick status per bugfix PR.

![BackportMatrix](../screenshots/backport_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBackportMatrix(s: *Stage) !void {
    try s.widget(zui.git.BackportMatrix{
        .title = "Backport Matrix",
        .branches = &.{ "v1.2", "v1.3", "v1.4" },
        .prs = &.{
            .{ .pr_number = 412, .title = "clamp hollandaise temp", .cells = .{ .landed, .landed, .landed, .not_needed } },
            .{ .pr_number = 419, .title = "fix brine overflow", .cells = .{ .conflict, .pending, .landed, .not_needed } },
            .{ .pr_number = 425, .title = "guard timer underflow", .cells = .{ .not_needed, .pending, .landed, .not_needed } },
            .{ .pr_number = 431, .title = "escape recipe quotes", .cells = .{ .pending, .landed, .landed, .not_needed } },
        },
    });
}
```

## Reference

From [`src/widget/backport_matrix.zig`](../../src/widget/backport_matrix.zig).

```zig
pub const BackportMatrix = struct {
    title: []const u8 = "Backport Matrix",
    branches: []const []const u8 = &.{ "v1.2", "v1.3", "v1.4" },
    prs: []const BackportPrRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    pick_requested: ?BackportTarget = null,
    show_titles: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No backport candidates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    landed_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    conflict_danger_style: Style = Style.default.withFg(.red).withBold(),
    na_muted_style: Style = Style.default.withDim(),
    pr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cellBadge(st: BackportCellState, active: bool) []const u8;

    pub fn takePick(self: *BackportMatrix) ?BackportTarget;

    pub fn handleKey(self: *BackportMatrix, key: Key) bool;

    pub fn handleMouse(self: *BackportMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BackportMatrix, area: Rect, buf: *Buffer) void;
};

pub const BackportCellState = enum {
    landed,
    pending,
    conflict,
    not_needed,
};

pub const BackportTarget = struct {
    row: usize,
    col: usize,
};

pub const BackportPrRow = struct {
    pr_number: u32,
    title: []const u8 = "",
    cells: [4]BackportCellState = .{ .pending, .pending, .pending, .not_needed },
};
```
