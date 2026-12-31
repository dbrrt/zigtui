# SecretRotationTable

`SecretRotationTable`: managed credentials table tracking rotation cadence,
last rotated age, next window, and dual-key grace overlap.

![SecretRotationTable](../screenshots/secret_rotation_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSecretRotationTable(s: *Stage) !void {
    try s.widget(zui.ops.SecretRotationTable{
        .title = "Secrets: vault/bistro",
        .secrets = &.{
            .{ .secret_path = "prod/pg-recipes-rw", .cadence_days = 30, .age_days = 1, .next_window = "29d", .state = .dual_key_overlap },
            .{ .secret_path = "prod/pos-stripe-key", .cadence_days = 90, .age_days = 96, .next_window = "-6d", .state = .overdue },
            .{ .secret_path = "prod/kds-jwt-hmac", .cadence_days = 30, .age_days = 27, .next_window = "3d", .state = .due_soon },
            .{ .secret_path = "prod/cdn-edge-token", .cadence_days = 60, .age_days = 14, .next_window = "46d", .state = .healthy },
        },
    });
}
```

## Reference

From [`src/widget/secret_rotation_table.zig`](../../src/widget/secret_rotation_table.zig).

```zig
pub const SecretRotationTable = struct {
    title: []const u8 = "Secret Rotation Schedule",
    secrets: []const SecretRotationRow = &.{},
    selected: usize = 0,
    rotate_requested: ?usize = null,
    show_cadence: bool = true,
    show_next_window: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No managed secrets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    overlap_info_style: Style = Style.default.withFg(.cyan).withBold(),
    due_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    overdue_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn overdueCount(self: SecretRotationTable) usize;

    pub fn takeRotate(self: *SecretRotationTable) ?usize;

    pub fn handleKey(self: *SecretRotationTable, key: Key) bool;

    pub fn handleMouse(self: *SecretRotationTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SecretRotationTable, area: Rect, buf: *Buffer) void;
};

pub const RotationHealth = enum {
    healthy,
    dual_key_overlap,
    due_soon,
    overdue,
};

pub const SecretRotationRow = struct {
    secret_path: []const u8,
    cadence_days: u16 = 30,
    age_days: u16 = 12,
    next_window: []const u8 = "18d",
    state: RotationHealth = .healthy,
};
```
