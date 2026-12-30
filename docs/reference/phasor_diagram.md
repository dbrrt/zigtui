# PhasorDiagram

`PhasorDiagram`: complex-plane rotating phasor vector arrows showing
amplitude and phase angle offsets relative to the `0 deg` reference axis.

![PhasorDiagram](../screenshots/phasor_diagram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPhasorDiagram(s: *Stage) !void {
    try s.widget(zui.charts.PhasorDiagram{
        .title = "3-Phase Deck Oven",
        .selected = 0,
        .vectors = &.{
            .{ .label = "L1", .amplitude = 232, .phase_deg = 0 },
            .{ .label = "L2", .amplitude = 228, .phase_deg = 120 },
            .{ .label = "L3", .amplitude = 230, .phase_deg = -120 },
            .{ .label = "I1", .amplitude = 148, .phase_deg = -24 },
        },
    });
}
```

## Reference

From [`src/widget/phasor_diagram.zig`](../../src/widget/phasor_diagram.zig).

```zig
pub const PhasorDiagram = struct {
    title: []const u8 = "Phasor Diagram",
    vectors: []const PhasorVector = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No phasors",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    secondary_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    tertiary_success_style: Style = Style.default.withFg(.green).withBold(),
    axis_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *PhasorDiagram, key: Key) bool;

    pub fn handleMouse(self: *PhasorDiagram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PhasorDiagram, area: Rect, buf: *Buffer) void;
};

pub const PhasorVector = struct {
    label: []const u8 = "",
    amplitude: f64,
    phase_deg: f64,
};
```
