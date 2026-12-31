# TemperatureDial

`TemperatureDial`: compact sampling-parameter strip (`temperature`, `top_p`,
`top_k`, `max_tokens`, and `seed`) with interactive keyboard/mouse tuning.

![TemperatureDial](../screenshots/temperature_dial.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTemperatureDial(s: *Stage) !void {
    try s.widget(zui.ai.TemperatureDial{
        .title = "Sampling Controls",
        .temperature = 0.65,
        .top_p = 0.92,
        .top_k = 40,
        .max_tokens = 2048,
        .seed = 42,
        .selected_param = 0,
    });
}
```

## Reference

From [`src/widget/temperature_dial.zig`](../../src/widget/temperature_dial.zig).

```zig
pub const TemperatureDial = struct {
    title: []const u8 = "Sampling Controls",
    temperature: f64 = 0.7,
    top_p: f64 = 0.95,
    top_k: u32 = 40,
    max_tokens: u32 = 2048,
    seed: u32 = 42,
    selected_param: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    deterministic_info_style: Style = Style.default.withFg(.cyan).withBold(),
    balanced_success_style: Style = Style.default.withFg(.green).withBold(),
    creative_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    param_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn regimeLabel(self: TemperatureDial) []const u8;

    pub fn handleKey(self: *TemperatureDial, key: Key) bool;

    pub fn handleMouse(self: *TemperatureDial, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TemperatureDial, area: Rect, buf: *Buffer) void;
};
```
