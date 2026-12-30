# PhasePortrait

`PhasePortrait`: state-space trajectory (`x` vs `dx/dt`) with zero-velocity
nullclines and equilibrium attractor marker.

![PhasePortrait](../screenshots/phase_portrait.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPhasePortrait(s: *Stage) !void {
    try s.widget(zui.charts.PhasePortrait{
        .title = "Sous-Vide Bath Orbit",
        .equilibrium_x = 62.5,
        .selected = 3,
        .trajectory = &.{
            .{ .x = 53.0, .dxdt = 4.6 },
            .{ .x = 58.5, .dxdt = 4.1 },
            .{ .x = 64.2, .dxdt = 1.8 },
            .{ .x = 65.8, .dxdt = -0.9 },
            .{ .x = 63.6, .dxdt = -1.7 },
            .{ .x = 61.1, .dxdt = -0.6 },
            .{ .x = 62.2, .dxdt = 0.4 },
            .{ .x = 62.5, .dxdt = 0.0 },
        },
    });
}
```

## Reference

From [`src/widget/phase_portrait.zig`](../../src/widget/phase_portrait.zig).

```zig
pub const PhasePortrait = struct {
    title: []const u8 = "Phase Portrait",
    trajectory: []const PhaseState = &.{},
    equilibrium_x: f64 = 0,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No trajectory",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    orbit_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    attractor_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *PhasePortrait, key: Key) bool;

    pub fn handleMouse(self: *PhasePortrait, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PhasePortrait, area: Rect, buf: *Buffer) void;
};

pub const PhaseState = struct {
    x: f64,
    dxdt: f64,
};
```
