# CoreMeters

`CoreMeters`: many small meters in columns, one for each core or disk.

![CoreMeters](../screenshots/core_meters.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCoreMeters(s: *Stage) !void {
    try s.widget(zui.CoreMeters{ .values = &.{ 0.34, 0.91, 0.12, 0.66, 0.48, 0.05, 0.73, 0.27 } });
}
```

## Reference

From [`src/widget/core_meters.zig`](../../src/widget/core_meters.zig).

```zig
pub const CoreMeters = struct {
    /// Each in [0, 1].
    values: []const f32,
    /// Defaults to numbers from 0.
    labels: []const []const u8 = &.{},
    /// 0 for as many as fit.
    columns: u16 = 0,
    min_width: u16 = 18,
    symbol: []const u8 = "|",
    thresholds: []const gauge.Threshold = &.{
        .{ .from = 0, .style = Style.default.withFg(.green) },
        .{ .from = 0.6, .style = Style.default.withFg(.yellow) },
        .{ .from = 0.85, .style = Style.default.withFg(.red) },
    },
    label_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withBold(),
    value_style: Style = Style.default.withDim(),

    /// Rows needed at this width.
    pub fn height(self: *const CoreMeters, width: u16) u16;

    pub fn render(self: CoreMeters, area: Rect, buf: *Buffer) void;
};
```
