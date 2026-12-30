# SloMatrix

`SloMatrix`: service-level objectives table showing target and current
attainment percentages, short/long error-budget burn rates, and alert state.

![SloMatrix](../screenshots/slo_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSloMatrix(s: *Stage) !void {
    try s.widget(zui.ops.SloMatrix{
        .selected = 0,
        .items = &.{
            .{ .name = "pos-checkout", .window = "30d", .target_pct = 99.9, .current_pct = 99.96, .burn_1h = 0.4, .burn_6h = 0.5 },
            .{ .name = "menu-search", .window = "30d", .target_pct = 99.5, .current_pct = 99.62, .burn_1h = 2.1, .burn_6h = 1.4 },
            .{ .name = "ticket-print", .window = "7d", .target_pct = 99.9, .current_pct = 99.41, .burn_1h = 9.4, .burn_6h = 4.8 },
            .{ .name = "table-sync", .window = "30d", .target_pct = 99.0, .current_pct = 99.88, .burn_1h = 0.2, .burn_6h = 0.3 },
        },
    });
}
```

## Reference

From [`src/widget/slo_matrix.zig`](../../src/widget/slo_matrix.zig).

```zig
pub const SloMatrix = struct {
    items: []const SloEntry = &.{},
    show_window: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No SLOs defined",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// SLO index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SloMatrix) ?usize;

    /// Evaluates whether an entry is `.ok`, `.warning`, or `.burning`.
    pub fn stateOf(item: SloEntry) SloState;

    pub fn handleKey(self: *SloMatrix, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SloMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SloMatrix, area: Rect, buf: *Buffer) void;
};

pub const SloState = enum { ok, warning, burning };

pub const SloEntry = struct {
    name: []const u8,
    window: []const u8 = "30d",
    target_pct: f64 = 99.9,
    current_pct: f64 = 99.95,
    burn_1h: f64 = 0.5,
    burn_6h: f64 = 0.5,
};
```
