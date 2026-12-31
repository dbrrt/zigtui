# StateLockList

`StateLockList`: infrastructure state locks table (`Terraform`/`Pulumi`)
showing workspace, holder, operation, acquired age, and force-unlock key.

![StateLockList](../screenshots/state_lock_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStateLockList(s: *Stage) !void {
    try s.widget(zui.ops.StateLockList{
        .title = "IaC Locks: bistro-infra",
        .locks = &.{
            .{ .workspace = "tf/prod-rds-recipes", .holder = "ci-481", .operation = "apply", .age_label = "42m", .stale = true },
            .{ .workspace = "tf/eu-eks-kitchen", .holder = "mateo", .operation = "plan", .age_label = "2m", .stale = false },
            .{ .workspace = "pulumi/edge-cdn", .holder = "camille", .operation = "up", .age_label = "5m", .stale = false },
            .{ .workspace = "tf/iam-bastion", .holder = "ci-390", .operation = "refresh", .age_label = "1m", .stale = false },
        },
    });
}
```

## Reference

From [`src/widget/state_lock_list.zig`](../../src/widget/state_lock_list.zig).

```zig
pub const StateLockList = struct {
    title: []const u8 = "IaC State Locks",
    locks: []const StateLockRow = &.{},
    selected: usize = 0,
    unlock_requested: ?usize = null,
    show_operations: bool = true,
    show_ages: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active infrastructure state locks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    op_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    workspace_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn staleLockCount(self: StateLockList) usize;

    pub fn takeForceUnlock(self: *StateLockList) ?usize;

    pub fn handleKey(self: *StateLockList, key: Key) bool;

    pub fn handleMouse(self: *StateLockList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StateLockList, area: Rect, buf: *Buffer) void;
};

pub const StateLockRow = struct {
    workspace: []const u8,
    holder: []const u8 = "ci-runner",
    operation: []const u8 = "apply",
    age_label: []const u8 = "3m",
    stale: bool = false,
};
```
