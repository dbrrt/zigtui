# LogicAnalyzer

`LogicAnalyzer`: multi-channel digital timing waveform viewer with protocol
decode annotations, trigger edge markers, and delta-time cursor readouts.

![LogicAnalyzer](../screenshots/logic_analyzer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLogicAnalyzer(s: *Stage) !void {
    try s.widget(zui.sys.LogicAnalyzer{
        .title = "I2C Probe Capture (24MHz)",
        .delta_cursor_us = 38,
        .channels = &.{
            .{ .channel_name = "I2C_SCL", .samples_bits = "1101010101010101011", .decode_tag = "400kHz", .trigger_sample = 2, .has_trigger = true },
            .{ .channel_name = "I2C_SDA", .samples_bits = "1001001000011010001", .decode_tag = "0x48+ACK" },
            .{ .channel_name = "ALRT_N", .samples_bits = "1111111111110000011", .decode_tag = "IRQ_LOW", .trigger_sample = 12, .has_trigger = true },
        },
    });
}
```

## Reference

From [`src/widget/logic_analyzer.zig`](../../src/widget/logic_analyzer.zig).

```zig
pub const LogicAnalyzer = struct {
    title: []const u8 = "Logic Analyzer (24MHz)",
    delta_cursor_us: u32 = 42,
    trigger_edge: TriggerEdgeKind = .rising,
    channels: []const LogicChannelRow = &.{},
    selected: usize = 0,
    arm_trigger_requested: ?usize = null,
    show_decode: bool = true,
    show_triggers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No logic analyzer channels captured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_success_style: Style = Style.default.withFg(.green).withBold(),
    low_muted_style: Style = Style.default.withDim(),
    trigger_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    decode_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn edgeGlyph(e: TriggerEdgeKind) []const u8;

    pub fn triggeredCount(self: LogicAnalyzer) usize;

    pub fn takeArmTrigger(self: *LogicAnalyzer) ?usize;

    pub fn handleKey(self: *LogicAnalyzer, key: Key) bool;

    pub fn handleMouse(self: *LogicAnalyzer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LogicAnalyzer, area: Rect, buf: *Buffer) void;
};

pub const TriggerEdgeKind = enum {
    rising,
    falling,
    either,
};

pub const LogicChannelRow = struct {
    channel_name: []const u8,
    samples_bits: []const u8,
    decode_tag: []const u8 = "",
    trigger_sample: u16 = 0,
    has_trigger: bool = false,
};
```
