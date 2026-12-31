# EnvironmentMatrix

`EnvironmentMatrix`: services-by-environments (`dev`, `staging`, `eu-prod`,
`us-prod`) grid showing deployed version, age, and cross-region version skew.

![EnvironmentMatrix](../screenshots/environment_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEnvironmentMatrix(s: *Stage) !void {
    try s.widget(zui.ops.EnvironmentMatrix{
        .matrix_title = "Envs: dev│stg│eu│us",
        .services = &.{
            .{ .service = "order-api", .dev_ver = "2.9", .staging_ver = "2.9", .eu_prod_ver = "2.9", .us_prod_ver = "2.8", .prod_age = "2h" },
            .{ .service = "kds-sync", .dev_ver = "1.5", .staging_ver = "1.5", .eu_prod_ver = "1.5", .us_prod_ver = "1.5", .prod_age = "1d" },
            .{ .service = "menu-idx", .dev_ver = "4.2", .staging_ver = "4.1", .eu_prod_ver = "4.1", .us_prod_ver = "4.1", .prod_age = "5d" },
            .{ .service = "oven-plc", .dev_ver = "0.9", .staging_ver = "0.9", .eu_prod_ver = "0.9", .us_prod_ver = "0.8", .prod_age = "4h" },
        },
    });
}
```

## Reference

From [`src/widget/environment_matrix.zig`](../../src/widget/environment_matrix.zig).

```zig
pub const EnvironmentMatrix = struct {
    matrix_title: []const u8 = "Env Matrix: dev/stg/eu/us",
    services: []const ServiceEnvRow = &.{},
    selected: usize = 0,
    promote_requested: ?usize = null,
    show_ages: bool = true,
    show_skew_badge: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No services in environment matrix",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    aligned_success_style: Style = Style.default.withFg(.green),
    skew_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    env_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rowHasProdSkew(sv: ServiceEnvRow) bool;

    pub fn prodSkewCount(self: EnvironmentMatrix) usize;

    pub fn takePromote(self: *EnvironmentMatrix) ?usize;

    pub fn handleKey(self: *EnvironmentMatrix, key: Key) bool;

    pub fn handleMouse(self: *EnvironmentMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EnvironmentMatrix, area: Rect, buf: *Buffer) void;
};

pub const ServiceEnvRow = struct {
    service: []const u8,
    dev_ver: []const u8 = "v2.9",
    staging_ver: []const u8 = "v2.9",
    eu_prod_ver: []const u8 = "v2.8",
    us_prod_ver: []const u8 = "v2.8",
    prod_age: []const u8 = "4h",
};
```
