# CouplingMatrix

`CouplingMatrix`: afferent (`Ca`) and efferent (`Ce`) package coupling and
Martin instability (`I`) grid highlighting cyclic and entangled module pairs.

![CouplingMatrix](../screenshots/coupling_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCouplingMatrix(s: *Stage) !void {
    try s.widget(zui.code.CouplingMatrix{
        .title = "Package Coupling",
        .selected = 1,
        .modules = &.{
            .{ .module = "stock", .afferent_ca = 14, .efferent_ce = 2, .edges = &.{ 0, 1, 1, 0 } },
            .{ .module = "sauce", .afferent_ca = 6, .efferent_ce = 8, .cycle = true, .edges = &.{ 4, 0, 6, 1 } },
            .{ .module = "pastry", .afferent_ca = 7, .efferent_ce = 3, .edges = &.{ 2, 1, 0, 0 } },
            .{ .module = "menu_ui", .afferent_ca = 1, .efferent_ce = 11, .edges = &.{ 3, 5, 2, 0 } },
        },
    });
}
```

## Reference

From [`src/widget/coupling_matrix.zig`](../../src/widget/coupling_matrix.zig).

```zig
pub const CouplingMatrix = struct {
    title: []const u8 = "Package Coupling",
    modules: []const ModuleCoupling = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_instability: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No package coupling data",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stable_success_style: Style = Style.default.withFg(.green),
    mid_info_style: Style = Style.default.withFg(.cyan),
    unstable_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cycle_danger_style: Style = Style.default.withFg(.red).withBold(),
    edge_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn cycleCount(self: CouplingMatrix) usize;

    pub fn instability(mc: ModuleCoupling) f32;

    pub fn takeInspect(self: *CouplingMatrix) ?usize;

    pub fn handleKey(self: *CouplingMatrix, key: Key) bool;

    pub fn handleMouse(self: *CouplingMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CouplingMatrix, area: Rect, buf: *Buffer) void;
};

pub const ModuleCoupling = struct {
    module: []const u8,
    afferent_ca: u16 = 0,
    efferent_ce: u16 = 0,
    cycle: bool = false,
    edges: []const u16 = &.{},
};
```
