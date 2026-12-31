# PsiPressureMeters

`PsiPressureMeters`: Linux Pressure Stall Information (`/proc/pressure/*`)
displaying `CPU`, `memory`, and `I/O` `some`/`full` `10s`/`60s`/`300s` stall `%`.

![PsiPressureMeters](../screenshots/psi_pressure_meters.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPsiPressureMeters(s: *Stage) !void {
    try s.widget(zui.sys.PsiPressureMeters{
        .title = "Linux PSI (/proc/pressure)",
        .resources = &.{
            .{ .resource_name = "cpu", .some_avg10_pct = 3.2, .some_avg60_pct = 2.4, .full_avg10_pct = 0.0, .total_stall_ms = 1420 },
            .{ .resource_name = "memory", .some_avg10_pct = 9.4, .some_avg60_pct = 6.1, .full_avg10_pct = 1.8, .total_stall_ms = 8900 },
            .{ .resource_name = "io", .some_avg10_pct = 27.6, .some_avg60_pct = 18.5, .full_avg10_pct = 11.4, .total_stall_ms = 51200 },
        },
    });
}
```

## Reference

From [`src/widget/psi_pressure_meters.zig`](../../src/widget/psi_pressure_meters.zig).

```zig
pub const PsiPressureMeters = struct {
    title: []const u8 = "Linux PSI (/proc/pressure)",
    resources: []const PsiResourceRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_avg60: bool = true,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No PSI stall metrics available",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    calm_success_style: Style = Style.default.withFg(.green),
    elevated_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stalled_danger_style: Style = Style.default.withFg(.red).withBold(),
    avg_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pressuredCount(self: PsiPressureMeters) usize;

    pub fn takeInspect(self: *PsiPressureMeters) ?usize;

    pub fn handleKey(self: *PsiPressureMeters, key: Key) bool;

    pub fn handleMouse(self: *PsiPressureMeters, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PsiPressureMeters, area: Rect, buf: *Buffer) void;
};

pub const PsiResourceRow = struct {
    resource_name: []const u8,
    some_avg10_pct: f32 = 0.0,
    some_avg60_pct: f32 = 0.0,
    full_avg10_pct: f32 = 0.0,
    total_stall_ms: u64 = 0,
};
```
