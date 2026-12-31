# RbacMatrix

`RbacMatrix`: roles-by-permissions access grid (`read`, `write`, `delete`,
`admin`) marking direct (`✓`), inherited (`~`), and denied (`·`) grants.

![RbacMatrix](../screenshots/rbac_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRbacMatrix(s: *Stage) !void {
    try s.widget(zui.ops.RbacMatrix{
        .title = "RBAC: bistro (R│W│D│A)",
        .roles = &.{
            .{ .role_name = "sre-breakglass", .scope = "global", .read = .inherited, .write = .direct, .delete = .direct, .admin = .direct },
            .{ .role_name = "menu-publisher", .scope = "prod", .read = .inherited, .write = .direct, .delete = .none, .admin = .none },
            .{ .role_name = "kitchen-kds-ro", .scope = "eu", .read = .direct, .write = .none, .delete = .none, .admin = .none },
            .{ .role_name = "finops-auditor", .scope = "org", .read = .inherited, .write = .none, .delete = .none, .admin = .none },
        },
    });
}
```

## Reference

From [`src/widget/rbac_matrix.zig`](../../src/widget/rbac_matrix.zig).

```zig
pub const RbacMatrix = struct {
    title: []const u8 = "RBAC Matrix (R│W│D│A)",
    roles: []const RbacRoleRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_scopes: bool = true,
    show_legend: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No RBAC roles defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    direct_success_style: Style = Style.default.withFg(.green).withBold(),
    inherited_info_style: Style = Style.default.withFg(.cyan),
    admin_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn grantCell(g: GrantOrigin) []const u8;

    pub fn adminRoleCount(self: RbacMatrix) usize;

    pub fn takeInspect(self: *RbacMatrix) ?usize;

    pub fn handleKey(self: *RbacMatrix, key: Key) bool;

    pub fn handleMouse(self: *RbacMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RbacMatrix, area: Rect, buf: *Buffer) void;
};

pub const GrantOrigin = enum {
    none,
    direct,
    inherited,
};

pub const RbacRoleRow = struct {
    role_name: []const u8,
    scope: []const u8 = "prod",
    read: GrantOrigin = .direct,
    write: GrantOrigin = .none,
    delete: GrantOrigin = .none,
    admin: GrantOrigin = .none,
};
```
