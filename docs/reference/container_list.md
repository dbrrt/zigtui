# ContainerList

`ContainerList`: containers in their projects, with their ports and what
they take.

![ContainerList](../screenshots/container_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawContainerList(s: *Stage) !void {
    const folded = try s.once([_]bool{ false, false });
    try s.widget(zui.sys.ContainerList{
        .folded = folded,
        .selected = 1,
        .groups = &.{
            .{ .name = "kitchen", .items = &.{
                .{ .name = "web", .image = "kitchen:2.5", .state = .healthy, .ports = "8080→80", .cpu = 0.34, .memory = 0.52 },
                .{ .name = "worker", .image = "kitchen:2.5", .state = .unhealthy, .cpu = 0.97, .memory = 0.8 },
                .{ .name = "database", .image = "postgres:17", .state = .healthy, .ports = "5432", .cpu = 0.12, .memory = 0.61 },
            } },
            .{ .name = "bar", .items = &.{
                .{ .name = "music", .image = "radio:latest", .state = .paused, .ports = "8000", .memory = 0.2 },
                .{ .name = "lights", .image = "lamps:1.1", .state = .exited },
            } },
        },
    });
}
```

## Reference

From [`src/widget/container_list.zig`](../../src/widget/container_list.zig).

```zig
pub const ContainerList = struct {
    groups: []const ContainerGroup = &.{},
    folded: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    group_style: Style = Style.default.withBold(),
    running_style: Style = Style.default.withFg(.green),
    paused_style: Style = Style.default.withFg(.yellow),
    failed_style: Style = Style.default.withFg(.red),
    port_style: Style = Style.default.withFg(.cyan),
    bar_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// `item` is null for the whole project.
    pub const Target = struct { group: usize, item: ?usize };

    pub const Request = union(enum) { toggle: Target, logs: Target, open: Target };

    pub fn takeRequest(self: *ContainerList) ?Request;

    /// Enter opens a container or folds a project, `s` starts or stops, `l`
    /// asks for the logs, and the left and right keys fold.
    pub fn handleKey(self: *ContainerList, key: Key, area: Rect) bool;

    /// A click selects or folds, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *ContainerList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ContainerList, area: Rect, buf: *Buffer) void;
};

pub const Container = struct {
    name: []const u8,
    image: []const u8 = "",
    state: enum { running, healthy, unhealthy, paused, exited } = .running,
    /// Such as `8080→80`.
    ports: []const u8 = "",
    /// From 0 to 1, of what it may use.
    cpu: f64 = 0,
    memory: f64 = 0,
};

pub const ContainerGroup = struct {
    name: []const u8,
    items: []const Container = &.{},
};
```
