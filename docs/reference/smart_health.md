# SmartHealth

`SmartHealth`: drive S.M.A.R.T. health list with status badge, wear life
bar, temperature, power-on hours, and reallocated sector warnings.

![SmartHealth](../screenshots/smart_health.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSmartHealth(s: *Stage) !void {
    try s.widget(zui.sys.SmartHealth{
        .selected = 0,
        .drives = &.{
            .{ .device = "nvme0n1", .model = "Samsung 990 Pro", .status = .passed, .life_pct = 97, .temp_c = 42, .power_on_hours = 5_400 },
            .{ .device = "nvme1n1", .model = "WD Black SN850", .status = .passed, .life_pct = 91, .temp_c = 46, .power_on_hours = 11_200 },
            .{ .device = "sda", .model = "IronWolf 8TB", .status = .warning, .life_pct = 22, .temp_c = 57, .power_on_hours = 38_900, .bad_sectors = 6 },
        },
    });
}
```

## Reference

From [`src/widget/smart_health.zig`](../../src/widget/smart_health.zig).

```zig
pub const SmartHealth = struct {
    drives: []const SmartDrive = &.{},
    show_hours: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No SMART drives",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Drive index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SmartHealth) ?usize;

    pub fn handleKey(self: *SmartHealth, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SmartHealth, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SmartHealth, area: Rect, buf: *Buffer) void;
};

pub const SmartStatus = enum { passed, warning, failing };

pub const SmartDrive = struct {
    device: []const u8,
    model: []const u8 = "",
    status: SmartStatus = .passed,
    /// Remaining drive life percentage from `0` to `100`.
    life_pct: u8 = 100,
    temp_c: u16 = 0,
    power_on_hours: u32 = 0,
    bad_sectors: u32 = 0,
};
```
