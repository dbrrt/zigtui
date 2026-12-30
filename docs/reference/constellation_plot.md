# ConstellationPlot

`ConstellationPlot`: digital modulation I/Q scatter (`QPSK`, `16-QAM`) with
quadrature decision grid, ideal symbol targets, and RMS EVM readout.

![ConstellationPlot](../screenshots/constellation_plot.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConstellationPlot(s: *Stage) !void {
    try s.widget(zui.charts.ConstellationPlot{
        .title = "Table Pager QPSK",
        .selected = 0,
        .symbols = &.{
            .{ .i = 0.96, .q = 1.05 },
            .{ .i = 1.07, .q = 0.94 },
            .{ .i = 0.92, .q = 0.97 },
            .{ .i = -1.04, .q = 0.96 },
            .{ .i = -0.93, .q = 1.06 },
            .{ .i = -1.02, .q = 1.01 },
            .{ .i = -0.97, .q = -1.05 },
            .{ .i = -1.06, .q = -0.93 },
            .{ .i = -0.95, .q = -0.98 },
            .{ .i = 1.04, .q = -0.96 },
            .{ .i = 0.94, .q = -1.05 },
            .{ .i = 1.01, .q = -0.99 },
        },
    });
}
```

## Reference

From [`src/widget/constellation_plot.zig`](../../src/widget/constellation_plot.zig).

```zig
pub const ConstellationPlot = struct {
    title: []const u8 = "Constellation",
    symbols: []const IqSymbol = &.{},
    /// Ideal constellation centroids (defaults to QPSK `±1 ± j1`).
    targets: []const IqSymbol = &qpsk_targets,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    symbol_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    target_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Root-mean-square Error Vector Magnitude (`%`) relative to nearest target.
    pub fn evmPercent(self: ConstellationPlot) f64;

    pub fn handleKey(self: *ConstellationPlot, key: Key) bool;

    pub fn handleMouse(self: *ConstellationPlot, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConstellationPlot, area: Rect, buf: *Buffer) void;
};

pub const IqSymbol = struct {
    i: f64,
    q: f64,
};

pub const qpsk_targets = [_]IqSymbol{
    .{ .i = 1.0, .q = 1.0 },
    .{ .i = -1.0, .q = 1.0 },
    .{ .i = -1.0, .q = -1.0 },
    .{ .i = 1.0, .q = -1.0 },
};
```
